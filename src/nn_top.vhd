library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity nn_top is
  generic (
    N_IN      : natural := 8;
    N_OUT     : natural := 6;
    DW        : natural := 16;
    ACCW      : natural := 40;
    FRAC_BITS : natural := 15
  );
  port (
    clk   : in  std_logic;
    rst   : in  std_logic;
    start : in  std_logic;
    busy  : out std_logic;
    done  : out std_logic;

    w_we   : in  std_logic;
    w_addr : in  unsigned(31 downto 0);
    w_din  : in  signed(DW-1 downto 0);

    x_we   : in  std_logic;
    x_addr : in  unsigned(31 downto 0);
    x_din  : in  signed(DW-1 downto 0);

    b_we   : in  std_logic;
    b_addr : in  unsigned(31 downto 0);
    b_din  : in  signed(DW-1 downto 0);

    y_re   : in  std_logic;
    y_addr : in  unsigned(31 downto 0);
    y_dout : out signed(DW-1 downto 0);
    y_rdy  : out std_logic
  );
end;

architecture rtl of nn_top is
begin
  U0: entity work.dense_engine
    generic map(
      N_IN=>N_IN, N_OUT=>N_OUT, DW=>DW, ACCW=>ACCW, FRAC_BITS=>FRAC_BITS,
      HAVE_BIAS=>true, HAVE_RELU=>false
    )
    port map(
      clk=>clk, rst=>rst, start=>start, busy=>busy, done=>done,
      w_we=>w_we, w_addr=>w_addr, w_din=>w_din,
      x_we=>x_we, x_addr=>x_addr, x_din=>x_din,
      b_we=>b_we, b_addr=>b_addr, b_din=>b_din,
      y_re=>y_re, y_addr=>y_addr, y_dout=>y_dout, y_rdy=>y_rdy
    );
end;
