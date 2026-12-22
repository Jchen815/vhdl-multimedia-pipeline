library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.multimedia_pkg.all;

entity multimedia_pipeline is
  generic (BUFFER_DEPTH : positive := 64);
  port (
    clk_i, reset_i : in std_logic;

    load_we_i : in std_logic;
    load_address_i : in natural range 0 to BUFFER_DEPTH - 1;
    load_instruction_i : in instruction_t;
    start_i : in std_logic;
    instruction_count_i : in natural range 0 to BUFFER_DEPTH;
    busy_o : out std_logic;

    done_o : out std_logic;
    debug_register_i : in natural range 0 to 31;
    debug_value_o : out vector128_t;

    stage_valid_o : out std_logic_vector(3 downto 0);

    wb_write_o : out std_logic;
    wb_destination_o : out natural range 0 to 31;
    wb_value_o : out vector128_t;
    ex_operation_o : out operation_t;
    id_operation_o : out operation_t
  );
end entity;

architecture rtl of multimedia_pipeline is
  subtype register_index_t is natural range 0 to 31;
  type instruction_buffer_t is array (natural range <>) of instruction_t;
  type register_file_t is array (register_index_t) of vector128_t;
  type operand_array_t is array (1 to 3) of vector128_t;
  constant ZERO_VECTOR : vector128_t := (others => '0');

  signal instructions : instruction_buffer_t(0 to BUFFER_DEPTH - 1);
  signal registers : register_file_t;
  signal busy, if_valid, id_valid, ex_valid, wb_valid : std_logic := '0';
  signal pc, program_length : natural range 0 to BUFFER_DEPTH := 0;
  signal id_instruction : instruction_t := (others => '0');
  signal id_operation, ex_operation : operation_t := OP_INVALID;
  signal id_operands, ex_operands : operand_array_t := (others => ZERO_VECTOR);
  signal ex_instruction : instruction_t := (others => '0');
  signal ex_destination, wb_destination : register_index_t := 0;
  signal ex_value, wb_value : vector128_t;
  signal ex_write, wb_write : std_logic;

  function reg_index(bits : std_logic_vector(4 downto 0))
    return register_index_t is
  begin
    return to_integer(unsigned(bits));
  end function;
begin
  if_valid <= '1' when busy = '1' and pc < program_length else '0';
  busy_o <= busy;
  stage_valid_o <= if_valid & id_valid & ex_valid & wb_valid;
  debug_value_o <= registers(debug_register_i);
  wb_write_o <= wb_valid and wb_write;
  wb_destination_o <= wb_destination;
  wb_value_o <= wb_value;
  ex_operation_o <= ex_operation;
  id_operation_o <= id_operation;

  decode_operands : process(id_valid, id_instruction, registers,
                          ex_valid, ex_write, ex_destination, ex_value,
                          wb_valid, wb_write, wb_destination, wb_value)
    impure function read_operand(address : register_index_t)
      return vector128_t is
    begin

      if ex_valid = '1' and ex_write = '1' and ex_destination = address then
        return ex_value;
      elsif wb_valid = '1' and wb_write = '1' and wb_destination = address then
        return wb_value;
      end if;
      return registers(address);
    end function;
    variable operation : operation_t;
  begin
    operation := OP_INVALID;
    if id_valid = '1' then
      operation := decode_operation(id_instruction);
    end if;
    id_operation <= operation;
    id_operands <= (others => ZERO_VECTOR);
    case operation is
      when OP_LI =>
        id_operands(1) <= read_operand(reg_index(id_instruction(4 downto 0)));
      when OP_SIMALS | OP_SIMAHS | OP_SIMSLS | OP_SIMSHS |
           OP_SLMALS | OP_SLMAHS | OP_SLMSLS | OP_SLMSHS =>
        id_operands(1) <= read_operand(reg_index(id_instruction(9 downto 5)));
        id_operands(2) <= read_operand(reg_index(id_instruction(14 downto 10)));
        id_operands(3) <= read_operand(reg_index(id_instruction(19 downto 15)));
      when OP_CNT1W | OP_BCW | OP_MLHCU | OP_CNTLZ =>
        id_operands(1) <= read_operand(reg_index(id_instruction(9 downto 5)));
      when OP_NOP | OP_INVALID =>
        null;
      when OP_ABSDB | OP_AU | OP_AHS | OP_AND | OP_MAXWS | OP_MINWS |
           OP_MLHU | OP_OR | OP_ROTW | OP_SFWU | OP_SFHS =>
        id_operands(1) <= read_operand(reg_index(id_instruction(9 downto 5)));
        id_operands(2) <= read_operand(reg_index(id_instruction(14 downto 10)));
    end case;
  end process;

  alu : entity work.multimedia_alu_core
    port map (
      operation_i => ex_operation,
      operand1_i => ex_operands(1),
      operand2_i => ex_operands(2),
      operand3_i => ex_operands(3),
      immediate_i => ex_instruction(20 downto 5),
      load_index_i => ex_instruction(23 downto 21),
      constant_i => ex_instruction(14 downto 10),
      result_o => ex_value,
      write_enable_o => ex_write
    );

  advance_pipeline : process(clk_i)
  begin
    if rising_edge(clk_i) then
      done_o <= '0';
      if reset_i = '1' then
        registers <= (others => ZERO_VECTOR);
        busy <= '0';
        pc <= 0;
        program_length <= 0;
        id_valid <= '0';
        ex_valid <= '0';
        wb_valid <= '0';
        ex_operation <= OP_INVALID;
        wb_write <= '0';
      elsif busy = '0' then
        if load_we_i = '1' then
          instructions(load_address_i) <= load_instruction_i;
        elsif start_i = '1' then
          pc <= 0;
          program_length <= instruction_count_i;
          if instruction_count_i = 0 then
            done_o <= '1';
          else
            busy <= '1';
          end if;
        end if;
      else

        id_valid <= if_valid;
        if if_valid = '1' then
          id_instruction <= instructions(pc);
          pc <= pc + 1;
        end if;

        ex_valid <= id_valid;
        ex_operation <= id_operation;
        ex_instruction <= id_instruction;
        ex_operands <= id_operands;
        if id_operation /= OP_INVALID then
          ex_destination <= reg_index(id_instruction(4 downto 0));
        end if;

        wb_valid <= ex_valid;
        wb_write <= ex_write;
        wb_destination <= ex_destination;
        wb_value <= ex_value;
        if wb_valid = '1' and wb_write = '1' then
          registers(wb_destination) <= wb_value;
        end if;

        if if_valid = '0' and id_valid = '0' and ex_valid = '0' then
          busy <= '0';
          done_o <= '1';
        end if;
      end if;
    end if;
  end process;
end architecture;
