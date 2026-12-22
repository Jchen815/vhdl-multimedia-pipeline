library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package multimedia_pkg is
  subtype vector128_t is std_logic_vector(127 downto 0);
  subtype instruction_t is std_logic_vector(24 downto 0);

  -- R4 mnemonic names are local labels for the descriptions in the handout.
  type operation_t is (
    OP_LI,
    OP_SIMALS, OP_SIMAHS, OP_SIMSLS,
    OP_SIMSHS, OP_SLMALS, OP_SLMAHS, OP_SLMSLS, OP_SLMSHS,
    OP_NOP, OP_ABSDB, OP_AU, OP_CNT1W, OP_AHS, OP_AND, OP_BCW,
    OP_MAXWS, OP_MINWS, OP_MLHU, OP_MLHCU, OP_OR, OP_CNTLZ,
    OP_ROTW, OP_SFWU, OP_SFHS, OP_INVALID
  );

  -- Instruction field layout.
  -- LI: bit 24 = 0; index [23:21]; immediate [20:5]; rd [4:0].
  -- R4: [24:23] = 10; function [22:20]; rs3 [19:15];
  --     rs2 [14:10]; rs1 [9:5]; rd [4:0].
  -- R3: [24:23] = 11; opcode [22:15] = xxxxFFFF;
  --     rs2/constant [14:10]; rs1 [9:5]; rd [4:0].
  function decode_operation(ir : instruction_t) return operation_t;
end package;

package body multimedia_pkg is
  function decode_operation(ir : instruction_t) return operation_t is
  begin
    if is_x(ir) then
      return OP_INVALID;
    elsif ir(24) = '0' then
      return OP_LI;
    elsif ir(23) = '0' then
      case ir(22 downto 20) is
        when "000" => return OP_SIMALS;
        when "001" => return OP_SIMAHS;
        when "010" => return OP_SIMSLS;
        when "011" => return OP_SIMSHS;
        when "100" => return OP_SLMALS;
        when "101" => return OP_SLMAHS;
        when "110" => return OP_SLMSLS;
        when "111" => return OP_SLMSHS;
        when others => return OP_INVALID;
      end case;
    else
      -- The four x bits are ignored, as stated by xxxx0000 ... xxxx1111.
      case ir(18 downto 15) is
        when "0000" => return OP_NOP;
        when "0001" => return OP_ABSDB;
        when "0010" => return OP_AU;
        when "0011" => return OP_CNT1W;
        when "0100" => return OP_AHS;
        when "0101" => return OP_AND;
        when "0110" => return OP_BCW;
        when "0111" => return OP_MAXWS;
        when "1000" => return OP_MINWS;
        when "1001" => return OP_MLHU;
        when "1010" => return OP_MLHCU;
        when "1011" => return OP_OR;
        when "1100" => return OP_CNTLZ;
        when "1101" => return OP_ROTW;
        when "1110" => return OP_SFWU;
        when "1111" => return OP_SFHS;
        when others => return OP_INVALID;
      end case;
    end if;
  end function;
end package body;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.multimedia_pkg.all;

-- Standalone behavioral execute-stage ALU. All three operands are values,
-- not register addresses. For LI, operand1_i must be the OLD destination rd.
-- There is no clock: the ALU is combinational, as an EX datapath should be.
entity multimedia_alu_core is
  port (
    operation_i    : in  operation_t;
    operand1_i     : in  vector128_t;
    operand2_i     : in  vector128_t;
    operand3_i     : in  vector128_t;
    immediate_i    : in  std_logic_vector(15 downto 0);
    load_index_i   : in  std_logic_vector(2 downto 0);
    constant_i     : in  std_logic_vector(4 downto 0);
    result_o       : out vector128_t;
    write_enable_o : out std_logic
  );
end entity;

architecture behavioral of multimedia_alu_core is
  -- Compare the W+1-bit result before narrowing. Narrowing first would lose
  -- the information required to distinguish overflow from an ordinary sum.
  function saturate(value : signed; width : positive) return signed is
    variable maximum : signed(width - 1 downto 0) := (others => '1');
    variable minimum : signed(width - 1 downto 0) := (others => '0');
  begin
    maximum(width - 1) := '0';
    minimum(width - 1) := '1';

    if value > resize(maximum, value'length) then
      return maximum;
    elsif value < resize(minimum, value'length) then
      return minimum;
    else
      return resize(value, width);
    end if;
  end function;
begin
  -- Explicit sensitivity list is supported by VHDL-2002.
  calculate : process(operation_i, operand1_i, operand2_i, operand3_i,
                      immediate_i, load_index_i, constant_i)
    variable result_v : vector128_t;
    variable write_v : std_logic;
    variable product32 : signed(31 downto 0);
    variable product64 : signed(63 downto 0);
    variable wide17 : signed(16 downto 0);
    variable wide33 : signed(32 downto 0);
    variable wide65 : signed(64 downto 0);
    variable unsigned_product : unsigned(31 downto 0);
    variable count, amount, field_low : natural;
    variable byte_a, byte_b : unsigned(7 downto 0);
    variable word_a, word_b : signed(31 downto 0);
    variable high_half, subtract_product : boolean;
  begin
    -- Assign every output on every evaluation: no inferred storage/latches.
    result_v := (others => '0');
    write_v := '1';
    high_half := false;
    subtract_product := false;

    case operation_i is
      when OP_NOP | OP_INVALID =>
        write_v := '0';

      when OP_LI =>
        result_v := operand1_i;
        field_low := 16 * to_integer(unsigned(load_index_i));
        result_v(field_low + 15 downto field_low) := immediate_i;

      when OP_SIMALS | OP_SIMAHS | OP_SIMSLS | OP_SIMSHS =>
        high_half := operation_i = OP_SIMAHS or operation_i = OP_SIMSHS;
        subtract_product := operation_i = OP_SIMSLS or operation_i = OP_SIMSHS;

        for lane in 0 to 3 loop
          field_low := 32 * lane;

          if high_half then
            field_low := field_low + 16;
          end if;

          product32 := signed(operand2_i(field_low + 15 downto field_low)) *
                       signed(operand3_i(field_low + 15 downto field_low));

          wide33 := resize(signed(operand1_i(32*lane + 31 downto 32*lane)), 33);

          if subtract_product then
            wide33 := wide33 - resize(product32, 33);
          else
            wide33 := wide33 + resize(product32, 33);
          end if;

          result_v(32*lane + 31 downto 32*lane) :=
            std_logic_vector(saturate(wide33, 32));
        end loop;

      when OP_SLMALS | OP_SLMAHS | OP_SLMSLS | OP_SLMSHS =>
        high_half := operation_i = OP_SLMAHS or operation_i = OP_SLMSHS;
        subtract_product := operation_i = OP_SLMSLS or operation_i = OP_SLMSHS;

        for lane in 0 to 1 loop
          field_low := 64 * lane;

          if high_half then
            field_low := field_low + 32;
          end if;

          product64 := signed(operand2_i(field_low + 31 downto field_low)) *
                       signed(operand3_i(field_low + 31 downto field_low));

          wide65 := resize(signed(operand1_i(64*lane + 63 downto 64*lane)), 65);

          if subtract_product then
            wide65 := wide65 - resize(product64, 65);
          else
            wide65 := wide65 + resize(product64, 65);
          end if;

          result_v(64*lane + 63 downto 64*lane) :=
            std_logic_vector(saturate(wide65, 64));
        end loop;

      when OP_ABSDB =>
        -- Byte contents are interpreted as unsigned magnitudes, 0..255.
        for lane in 0 to 15 loop
          byte_a := unsigned(operand1_i(8*lane + 7 downto 8*lane));
          byte_b := unsigned(operand2_i(8*lane + 7 downto 8*lane));

          if byte_a >= byte_b then
            result_v(8*lane + 7 downto 8*lane) :=
              std_logic_vector(byte_a - byte_b);
          else
            result_v(8*lane + 7 downto 8*lane) :=
              std_logic_vector(byte_b - byte_a);
          end if;
        end loop;

      when OP_AU =>
        for lane in 0 to 3 loop
          result_v(32*lane + 31 downto 32*lane) := std_logic_vector(
            unsigned(operand1_i(32*lane + 31 downto 32*lane)) +
            unsigned(operand2_i(32*lane + 31 downto 32*lane)));
        end loop;

      when OP_CNT1W =>
        for lane in 0 to 3 loop
          count := 0;

          for bit_number in 0 to 31 loop
            if operand1_i(32*lane + bit_number) = '1' then
              count := count + 1;
            end if;
          end loop;

          result_v(32*lane + 31 downto 32*lane) :=
            std_logic_vector(to_unsigned(count, 32));
        end loop;

      when OP_AHS | OP_SFHS =>
        for lane in 0 to 7 loop
          if operation_i = OP_AHS then
            wide17 :=
              resize(signed(operand1_i(16*lane + 15 downto 16*lane)), 17) +
              resize(signed(operand2_i(16*lane + 15 downto 16*lane)), 17);
          else
            -- Subtract FROM the second source: rs2 minus rs1.
            wide17 :=
              resize(signed(operand2_i(16*lane + 15 downto 16*lane)), 17) -
              resize(signed(operand1_i(16*lane + 15 downto 16*lane)), 17);
          end if;

          result_v(16*lane + 15 downto 16*lane) :=
            std_logic_vector(saturate(wide17, 16));
        end loop;

      when OP_AND =>
        result_v := operand1_i and operand2_i;

      when OP_BCW =>
        for lane in 0 to 3 loop
          result_v(32*lane + 31 downto 32*lane) := operand1_i(31 downto 0);
        end loop;

      when OP_MAXWS | OP_MINWS =>
        for lane in 0 to 3 loop
          word_a := signed(operand1_i(32*lane + 31 downto 32*lane));
          word_b := signed(operand2_i(32*lane + 31 downto 32*lane));

          if (operation_i = OP_MAXWS and word_a >= word_b) or
             (operation_i = OP_MINWS and word_a <= word_b) then
            result_v(32*lane + 31 downto 32*lane) :=
              std_logic_vector(word_a);
          else
            result_v(32*lane + 31 downto 32*lane) :=
              std_logic_vector(word_b);
          end if;
        end loop;

      when OP_MLHU | OP_MLHCU =>
        for lane in 0 to 3 loop
          if operation_i = OP_MLHU then
            unsigned_product :=
              unsigned(operand1_i(32*lane + 15 downto 32*lane)) *
              unsigned(operand2_i(32*lane + 15 downto 32*lane));
          else
            -- The instruction's 5-bit constant is NOT a register value.
            unsigned_product :=
              unsigned(operand1_i(32*lane + 15 downto 32*lane)) *
              resize(unsigned(constant_i), 16);
          end if;

          result_v(32*lane + 31 downto 32*lane) :=
            std_logic_vector(unsigned_product);
        end loop;

      when OP_OR =>
        result_v := operand1_i or operand2_i;

      when OP_CNTLZ =>
        for lane in 0 to 3 loop
          count := 0;

          for bit_number in 31 downto 0 loop
            exit when operand1_i(32*lane + bit_number) = '1';
            count := count + 1;
          end loop;

          result_v(32*lane + 31 downto 32*lane) :=
            std_logic_vector(to_unsigned(count, 32));
        end loop;

      when OP_ROTW =>
        for lane in 0 to 3 loop
          amount :=
            to_integer(unsigned(operand2_i(32*lane + 4 downto 32*lane)));

          result_v(32*lane + 31 downto 32*lane) := std_logic_vector(
            rotate_right(
              unsigned(operand1_i(32*lane + 31 downto 32*lane)),
              amount
            )
          );
        end loop;

      when OP_SFWU =>
        for lane in 0 to 3 loop
          result_v(32*lane + 31 downto 32*lane) := std_logic_vector(
            unsigned(operand2_i(32*lane + 31 downto 32*lane)) -
            unsigned(operand1_i(32*lane + 31 downto 32*lane)));
        end loop;
    end case;

    result_o <= result_v;
    write_enable_o <= write_v;
  end process;
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use work.multimedia_pkg.all;

-- Decode a 25-bit instruction and connect it to the ALU core.
entity multimedia_alu is
  port (
    instruction_i  : in  instruction_t;
    operand1_i     : in  vector128_t;
    operand2_i     : in  vector128_t;
    operand3_i     : in  vector128_t;
    result_o       : out vector128_t;
    write_enable_o : out std_logic;
    destination_o  : out std_logic_vector(4 downto 0)
  );
end entity;

architecture rtl of multimedia_alu is
  signal operation : operation_t;
begin
  operation <= decode_operation(instruction_i);
  destination_o <= instruction_i(4 downto 0);

  core : entity work.multimedia_alu_core
    port map (
      operation_i => operation,
      operand1_i => operand1_i,
      operand2_i => operand2_i,
      operand3_i => operand3_i,
      immediate_i => instruction_i(20 downto 5),
      load_index_i => instruction_i(23 downto 21),
      constant_i => instruction_i(14 downto 10),
      result_o => result_o,
      write_enable_o => write_enable_o
    );
end architecture;
