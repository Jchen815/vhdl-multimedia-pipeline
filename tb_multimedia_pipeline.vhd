library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.multimedia_pkg.all;

entity tb_multimedia_pipeline is
end entity;

architecture test of tb_multimedia_pipeline is
  function bits(value : natural; width : positive) return std_logic_vector is
  begin
    return std_logic_vector(to_unsigned(value, width));
  end function;

  function li(rd, lane, value : natural) return instruction_t is
  begin
    return '0' & bits(lane, 3) & bits(value, 16) & bits(rd, 5);
  end function;

  function r3(opcode, rd, rs1, rs2 : natural) return instruction_t is
  begin
    return "11" & bits(opcode, 8) & bits(rs2, 5) & bits(rs1, 5) & bits(rd, 5);
  end function;

  function r4(opcode, rd, rs1, rs2, rs3 : natural) return instruction_t is
  begin
    return "10" & bits(opcode, 3) & bits(rs3, 5) & bits(rs2, 5) &
           bits(rs1, 5) & bits(rd, 5);
  end function;

  function words(value : std_logic_vector(31 downto 0)) return vector128_t is
  begin
    return value & value & value & value;
  end function;

  function hex_string(value : vector128_t) return string is
    constant digits : string := "0123456789ABCDEF";
    variable result : string(1 to 32);
    variable nibble : std_logic_vector(3 downto 0);
  begin
    for i in result'range loop
      nibble := value(131 - 4*i downto 128 - 4*i);
      if is_x(nibble) then
        result(i) := 'X';
      else
        result(i) := digits(to_integer(unsigned(nibble)) + 1);
      end if;
    end loop;
    return result;
  end function;

  function stage_operation_text(valid : std_logic; operation : operation_t)
    return string is
  begin
    if valid = '1' then
      return operation_t'image(operation);
    end if;
    return "EMPTY";
  end function;

  type program_t is array (natural range <>) of instruction_t;

  constant program : program_t := (
    li(13, 2, 3),
    li(14, 2, 7),
    li(9, 1, 1),
    li(9, 0, 20),
    li(9, 3, 1),
    li(9, 2, 20),
    li(9, 5, 1),
    li(9, 4, 20),
    li(9, 7, 1),
    li(9, 6, 20),
    li(10, 1, 2),
    li(10, 0, 3),
    li(10, 3, 2),
    li(10, 2, 3),
    li(10, 5, 2),
    li(10, 4, 3),
    li(10, 7, 2),
    li(10, 6, 3),
    li(11, 1, 4),
    li(11, 0, 5),
    li(11, 3, 4),
    li(11, 2, 5),
    li(11, 5, 4),
    li(11, 4, 5),
    li(11, 7, 4),
    li(11, 6, 5),
    r4(0, 12, 9, 10, 11),
    r4(1, 12, 9, 10, 11),
    r4(2, 12, 9, 10, 11),
    r4(3, 12, 9, 10, 11),
    r4(4, 12, 9, 10, 11),
    r4(5, 12, 9, 13, 14),
    r4(6, 12, 9, 10, 11),
    r4(7, 12, 9, 13, 14),
    r3(0, 9, 0, 0),
    r3(1, 12, 9, 10),
    r3(2, 12, 9, 10),
    r3(3, 12, 9, 0),
    r3(4, 12, 9, 10),
    r3(5, 3, 12, 10),
    r3(6, 4, 3, 0),
    r3(7, 12, 9, 10),
    r3(8, 12, 9, 10),
    r3(9, 12, 9, 10),
    r3(10, 7, 9, 3),
    r3(11, 5, 9, 7),
    r3(12, 12, 9, 0),
    r3(13, 12, 9, 10),
    r3(14, 12, 9, 10),
    r3(15, 12, 9, 10)
  );

  type expectation_t is record
    destination : natural;
    value : vector128_t;
    write_enable : std_logic;
  end record;
  type expectations_t is array (program'range) of expectation_t;
  constant expected : expectations_t := (
    (13, x"00000000000000000000000300000000", '1'),
    (14, x"00000000000000000000000700000000", '1'),
    (9, x"00000000000000000000000000010000", '1'),
    (9, x"00000000000000000000000000010014", '1'),
    (9, x"00000000000000000001000000010014", '1'),
    (9, x"00000000000000000001001400010014", '1'),
    (9, x"00000000000100000001001400010014", '1'),
    (9, x"00000000000100140001001400010014", '1'),
    (9, x"00010000000100140001001400010014", '1'),
    (9, x"00010014000100140001001400010014", '1'),
    (10, x"00000000000000000000000000020000", '1'),
    (10, x"00000000000000000000000000020003", '1'),
    (10, x"00000000000000000002000000020003", '1'),
    (10, x"00000000000000000002000300020003", '1'),
    (10, x"00000000000200000002000300020003", '1'),
    (10, x"00000000000200030002000300020003", '1'),
    (10, x"00020000000200030002000300020003", '1'),
    (10, x"00020003000200030002000300020003", '1'),
    (11, x"00000000000000000000000000040000", '1'),
    (11, x"00000000000000000000000000040005", '1'),
    (11, x"00000000000000000004000000040005", '1'),
    (11, x"00000000000000000004000500040005", '1'),
    (11, x"00000000000400000004000500040005", '1'),
    (11, x"00000000000400050004000500040005", '1'),
    (11, x"00040000000400050004000500040005", '1'),
    (11, x"00040005000400050004000500040005", '1'),
    (12, x"00010023000100230001002300010023", '1'),
    (12, x"0001001C0001001C0001001C0001001C", '1'),
    (12, x"00010005000100050001000500010005", '1'),
    (12, x"0001000C0001000C0001000C0001000C", '1'),
    (12, x"0001001C001700230001001C00170023", '1'),
    (12, x"00010014000100140001001400010029", '1'),
    (12, x"0001000BFFEB00050001000BFFEB0005", '1'),
    (12, x"0001001400010014000100140000FFFF", '1'),
    (9, words(x"00010014"), '0'),
    (12, words(x"00010011"), '1'),
    (12, words(x"00030017"), '1'),
    (12, words(x"00000003"), '1'),
    (12, words(x"00030017"), '1'),
    (3, words(x"00020003"), '1'),
    (4, words(x"00020003"), '1'),
    (12, words(x"00020003"), '1'),
    (12, words(x"00010014"), '1'),
    (12, words(x"0000003C"), '1'),
    (7, words(x"0000003C"), '1'),
    (5, words(x"0001003C"), '1'),
    (12, words(x"0000000F"), '1'),
    (12, words(x"80002002"), '1'),
    (12, words(x"0000FFEF"), '1'),
    (12, words(x"0001FFEF"), '1')
  );

  signal clk, reset, load_we, start : std_logic := '0';
  signal finished : boolean := false;
  signal load_address : natural range program'range := 0;
  signal count : natural range 0 to program'length := program'length;
  signal load_instruction : instruction_t := (others => '0');
  signal busy, done, wb_write : std_logic;
  signal stage_valid : std_logic_vector(3 downto 0);
  signal id_operation, ex_operation : operation_t;
  signal debug_register, wb_destination : natural range 0 to 31 := 0;
  signal debug_value, wb_value : vector128_t;
begin
  clk <= not clk after 5 ns when not finished else '0';

  dut : entity work.multimedia_pipeline
    generic map (BUFFER_DEPTH => program'length)
    port map (
      clk_i => clk, reset_i => reset,
      load_we_i => load_we, load_address_i => load_address,
      load_instruction_i => load_instruction, start_i => start,
      instruction_count_i => count, busy_o => busy, done_o => done,
      debug_register_i => debug_register, debug_value_o => debug_value,
      stage_valid_o => stage_valid, wb_write_o => wb_write,
      wb_destination_o => wb_destination, wb_value_o => wb_value,
      ex_operation_o => ex_operation, id_operation_o => id_operation
    );

  stimulus : process
    type coverage_t is array (operation_t) of natural;
    variable coverage : coverage_t := (others => 0);
    variable operation : operation_t;

    procedure tick is
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;
  begin
    reset <= '1';
    tick;
    reset <= '0';
    load_we <= '1';
    for address in program'range loop
      load_address <= address;
      load_instruction <= program(address);
      tick;
    end loop;
    load_we <= '0';

    start <= '1';
    tick;
    start <= '0';
    assert stage_valid = "1000" and busy = '1' severity failure;
    tick;
    assert stage_valid = "1100" severity failure;
    tick;
    assert stage_valid = "1110" severity failure;
    tick;
    assert stage_valid = "1111" severity failure;

    for i in program'range loop
      operation := decode_operation(program(i));
      assert stage_valid(0) = '1' and wb_write = expected(i).write_enable
        report "Incorrect WB timing or enable for instruction " & integer'image(i)
        severity failure;
      if expected(i).write_enable = '1' then
        assert wb_destination = expected(i).destination and
               wb_value = expected(i).value
          report "Incorrect WB result for instruction " & integer'image(i) &
                 " (" & operation_t'image(operation) & ")" &
                 " expected " & hex_string(expected(i).value) &
                 " got " & hex_string(wb_value)
          severity failure;
      end if;
      debug_register <= expected(i).destination;
      tick;
      assert debug_value = expected(i).value
        report "Unexpected register value after " & operation_t'image(operation) &
               " at instruction " & integer'image(i)
        severity failure;
      coverage(operation) := coverage(operation) + 1;
    end loop;

    for op in OP_LI to OP_SFHS loop
      assert coverage(op) > 0
        report "Missing pipeline coverage for " & operation_t'image(op)
        severity failure;

    end loop;

    assert done = '1' and busy = '0' and stage_valid = "0000" and wb_write = '0'
      report "Pipeline did not drain" severity failure;
    tick;
    assert done = '0' report "Done must be a one-cycle pulse" severity failure;

    count <= 0;
    start <= '1';
    tick;
    start <= '0';
    assert done = '1' and busy = '0' and stage_valid = "0000"
      report "Empty program should complete immediately" severity failure;

    reset <= '1';
    tick;
    reset <= '0';
    debug_register <= 9;
    count <= 4;
    load_we <= '1';
    load_address <= 0;
    load_instruction <= li(9, 0, 16#5353#);
    tick;
    for address in 1 to 3 loop
      load_address <= address;
      load_instruction <= r3(0, 9, 0, 0);
      tick;
    end loop;
    load_we <= '0';
    start <= '1';
    tick;
    start <= '0';
    tick;
    tick;
    assert stage_valid(2) = '1' and id_operation = OP_NOP
      report "First NOP did not reach Decode" severity failure;
    tick;
    assert stage_valid(1) = '1' and ex_operation = OP_NOP
      report "First NOP did not reach Execute" severity failure;
    tick;
    assert debug_value = bits(16#5353#, 128)
      report "Dedicated NOP run did not initialize R9" severity failure;

    for nop_number in 1 to 3 loop
      assert stage_valid(0) = '1' and wb_write = '0'
        report "Incorrect Write Back for NOP " & integer'image(nop_number)
        severity failure;
      tick;
      assert debug_value = bits(16#5353#, 128)
        report "NOP changed R9 at instruction " & integer'image(nop_number)
        severity failure;
    end loop;
    assert done = '1' and stage_valid = "0000"
      report "Pipeline did not drain after the NOP run" severity failure;

    finished <= true;
    wait;
  end process;

  log_results : process
    file results : text open write_mode is "pipeline_results.txt";
    variable row : line;
    variable cycle : natural := 0;
    variable edge_time : time;
    variable reset_at_edge, load_at_edge, start_at_edge : std_logic;
  begin
    write(row, string'("cycle,edge_time,reset,load_we,start,busy,done,") &
               "stage_valid_decimal,if_valid,id_valid,ex_valid,wb_valid," &
               "id_operation,ex_operation,wb_write,wb_destination,wb_value_hex");
    writeline(results, row);

    loop
      wait until rising_edge(clk);
      edge_time := now;
      reset_at_edge := reset;
      load_at_edge := load_we;
      start_at_edge := start;
      wait for 1 ns;
      cycle := cycle + 1;

      write(row, cycle);
      write(row, "," & time'image(edge_time));
      write(row, "," & std_logic'image(reset_at_edge));
      write(row, "," & std_logic'image(load_at_edge));
      write(row, "," & std_logic'image(start_at_edge));
      write(row, "," & std_logic'image(busy));
      write(row, "," & std_logic'image(done));
      write(row, "," & integer'image(to_integer(unsigned(stage_valid))));
      for stage in stage_valid'range loop
        write(row, "," & std_logic'image(stage_valid(stage)));
      end loop;
      write(row, "," & stage_operation_text(stage_valid(2), id_operation));
      write(row, "," & stage_operation_text(stage_valid(1), ex_operation));
      write(row, "," & std_logic'image(wb_write));

      if wb_write = '1' then
        write(row, "," & integer'image(wb_destination));
        write(row, "," & hex_string(wb_value));
      else
        write(row, string'(",,"));
      end if;

      writeline(results, row);
    end loop;
  end process;
end architecture;
