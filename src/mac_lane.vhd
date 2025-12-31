library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mac_lane is
  generic (
    DW   : natural := 16;
    ACCW : natural := 40
  );
  port (
    clk   : in  std_logic;
    rst   : in  std_logic;
    clear : in  std_logic;
    en    : in  std_logic;
    a_in  : in  signed(DW-1 downto 0);
    b_in  : in  signed(DW-1 downto 0);
    acc_o : out signed(ACCW-1 downto 0)
  );
end;

architecture rtl of mac_lane is
  signal a_r, b_r  : signed(DW-1 downto 0);
  signal mult_r    : signed(2*DW-1 downto 0);
  signal acc       : signed(ACCW-1 downto 0);
begin
  process(clk)
  begin
    if rising_edge(clk) then
      if rst='1' then
        a_r <= (others=>'0');
        b_r <= (others=>'0');
        mult_r <= (others=>'0');
        acc <= (others=>'0');
      else
        a_r <= a_in;
        b_r <= b_in;
        mult_r <= a_r * b_r;  -- DSP inference
        if clear='1' then
          acc <= (others=>'0');
        elsif en='1' then
          acc <= resize(acc, ACCW) + resize(mult_r, ACCW);
        end if;
      end if;
    end if;
  end process;
  acc_o <= acc;
end;
