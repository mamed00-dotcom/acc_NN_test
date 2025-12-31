library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_dense_engine is end;
architecture sim of tb_dense_engine is
  constant N_IN      : natural := 4;
  constant N_OUT     : natural := 3;
  constant DW        : natural := 16;
  constant ACCW      : natural := 40;
  constant FRAC_BITS : natural := 7;

  signal clk, rst, start, busy, done : std_logic := '0';
  signal w_we, x_we, b_we, y_re      : std_logic := '0';
  signal w_addr, x_addr, b_addr, y_addr : unsigned(31 downto 0) := (others=>'0');
  signal w_din, x_din, b_din, y_dout    : signed(DW-1 downto 0);
  signal y_rdy : std_logic;

  function to_q(x : integer) return signed is
  begin
    return to_signed(x * (2**FRAC_BITS), DW);
  end function;
begin
  clk <= not clk after 5 ns;

  UUT: entity work.dense_engine
    generic map(N_IN=>N_IN, N_OUT=>N_OUT, DW=>DW, ACCW=>ACCW, FRAC_BITS=>FRAC_BITS,
                HAVE_BIAS=>true, HAVE_RELU=>false)
    port map(
      clk=>clk, rst=>rst, start=>start, busy=>busy, done=>done,
      w_we=>w_we, w_addr=>w_addr, w_din=>w_din,
      x_we=>x_we, x_addr=>x_addr, x_din=>x_din,
      b_we=>b_we, b_addr=>b_addr, b_din=>b_din,
      y_re=>y_re, y_addr=>y_addr, y_dout=>y_dout, y_rdy=>y_rdy
    );

  process
    variable o,i : integer;
  begin
    rst <= '1'; wait for 30 ns; rst <= '0'; wait for 20 ns;

    -- x = [1.0, -0.5, 2.0, 0.25]
    for i in 0 to N_IN-1 loop
      x_we <= '1'; x_addr <= to_unsigned(i,32);
      case i is
        when 0 => x_din <= to_q(1);
        when 1 => x_din <= -to_q(1)/2;
        when 2 => x_din <= to_q(2);
        when others => x_din <= to_q(1)/4;
      end case;
      wait until rising_edge(clk);
    end loop;
    x_we <= '0';

    -- b = [0.1, -0.2, 0.0]
    for o in 0 to N_OUT-1 loop
      b_we <= '1'; b_addr <= to_unsigned(o,32);
      case o is
        when 0 => b_din <= to_signed( ( (1 * (2**FRAC_BITS)) / 10 ), DW);
        when 1 => b_din <= -to_signed( ( (2 * (2**FRAC_BITS)) / 10 ), DW);
        when others => b_din <= to_signed(0, DW);
      end case;
      wait until rising_edge(clk);
    end loop;
    b_we <= '0';

    -- W rows
    w_we <= '1';
    -- y0: [0.5, 1.0, -1.5, 0.25]
    w_addr<=to_unsigned(0,32); w_din<=to_q(1)/2;  wait until rising_edge(clk);
    w_addr<=to_unsigned(1,32); w_din<=to_q(1);    wait until rising_edge(clk);
    w_addr<=to_unsigned(2,32); w_din<=-to_q(3)/2; wait until rising_edge(clk);
    w_addr<=to_unsigned(3,32); w_din<=to_q(1)/4;  wait until rising_edge(clk);
    -- y1: [2.0, -1.0, 0.0, 0.5]
    w_addr<=to_unsigned(4,32); w_din<=to_q(2);    wait until rising_edge(clk);
    w_addr<=to_unsigned(5,32); w_din<=-to_q(1);   wait until rising_edge(clk);
    w_addr<=to_unsigned(6,32); w_din<=to_signed(0,DW); wait until rising_edge(clk);
    w_addr<=to_unsigned(7,32); w_din<=to_q(1)/2;  wait until rising_edge(clk);
    -- y2: [-0.5, 0.75, 1.25, -0.25]
    w_addr<=to_unsigned(8,32);  w_din<=-to_q(1)/2; wait until rising_edge(clk);
    w_addr<=to_unsigned(9,32);  w_din<= (to_q(3)/4); wait until rising_edge(clk);
    w_addr<=to_unsigned(10,32); w_din<= (to_q(5)/4); wait until rising_edge(clk);
    w_addr<=to_unsigned(11,32); w_din<=-(to_q(1)/4); wait until rising_edge(clk);
    w_we <= '0';

    wait for 20 ns;
    start <= '1'; wait until rising_edge(clk); start <= '0';

    wait until done='1'; wait until rising_edge(clk);

    for o in 0 to N_OUT-1 loop
      y_addr <= to_unsigned(o,32); y_re <= '1'; wait until rising_edge(clk);
      y_re <= '0'; wait until rising_edge(clk);
      if y_rdy='1' then
        report "Y(" & integer'image(o) & ") = " & integer'image(to_integer(y_dout));
      end if;
    end loop;

    wait;
  end process;
end;
