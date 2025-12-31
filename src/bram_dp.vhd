library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- True dual-port RAM (1 clock)
--  - Registered read data
--  - Per-port enable
--  - Optional write-first behavior
--  - Optional MIF initialization (Quartus: ram_init_file)
entity bram_dp is
  generic (
    AW             : natural := 10;         -- address width (depth = 2**AW)
    DW             : natural := 16;         -- data width (signed)
    WRITE_FIRST_A  : boolean := true;       -- A-port write-first (else read-first)
    WRITE_FIRST_B  : boolean := true;       -- B-port write-first (else read-first)
    INIT_FILE      : string  := ""          -- e.g. "mem.mif" (optional)
  );
  port (
    clk   : in  std_logic;

    -- Port A (host or compute)
    ena   : in  std_logic := '1';
    a_we  : in  std_logic;
    a_addr: in  unsigned(AW-1 downto 0);
    a_din : in  signed(DW-1 downto 0);
    a_dout: out signed(DW-1 downto 0);

    -- Port B (host or compute)
    enb   : in  std_logic := '1';
    b_we  : in  std_logic;
    b_addr: in  unsigned(AW-1 downto 0);
    b_din : in  signed(DW-1 downto 0);
    b_dout: out signed(DW-1 downto 0)
  );
end entity;

architecture rtl of bram_dp is
  subtype word_t is signed(DW-1 downto 0);
  type ram_t is array (0 to (2**AW)-1) of word_t;
  signal ram : ram_t;

  -- Quartus inference hints
  attribute ramstyle      : string;
  attribute ramstyle of ram : signal is "M10K";         -- maps to M9K/M10K as available

  attribute no_rw_check   : string;                     -- suppress R/W collision warnings
  attribute no_rw_check of ram : signal is "true";

  attribute ram_init_file : string;                     -- optional MIF initialization
  attribute ram_init_file of ram : signal is INIT_FILE;

  -- registered outputs
  signal a_q, b_q : word_t := (others => '0');
begin
  a_dout <= a_q;
  b_dout <= b_q;

  process(clk)
    variable a_addr_i : integer;
    variable b_addr_i : integer;
  begin
    if rising_edge(clk) then
      a_addr_i := to_integer(a_addr);
      b_addr_i := to_integer(b_addr);

      -- Port A
      if ena = '1' then
        if a_we = '1' then
          ram(a_addr_i) <= a_din;
          if WRITE_FIRST_A then
            a_q <= a_din;                 -- write-first behavior
          else
            a_q <= ram(a_addr_i);         -- read-first (old data)
          end if;
        else
          a_q <= ram(a_addr_i);           -- pure read
        end if;
      end if;

      -- Port B
      if enb = '1' then
        if b_we = '1' then
          ram(b_addr_i) <= b_din;
          if WRITE_FIRST_B then
            b_q <= b_din;                 -- write-first behavior
          else
            b_q <= ram(b_addr_i);         -- read-first (old data)
          end if;
        else
          b_q <= ram(b_addr_i);           -- pure read
        end if;
      end if;

    end if;
  end process;
end architecture;
