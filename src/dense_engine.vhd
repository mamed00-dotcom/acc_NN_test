library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.fixed_pkg.all;  -- aw_min1, finalize_acc

entity dense_engine is
  generic (
    N_IN      : natural := 8;
    N_OUT     : natural := 6;
    DW        : natural := 16;
    ACCW      : natural := 40;
    FRAC_BITS : natural := 15;
    HAVE_BIAS : boolean := true;
    HAVE_RELU : boolean := false
  );
  port (
    clk   : in  std_logic;
    rst   : in  std_logic;
    start : in  std_logic;
    busy  : out std_logic;
    done  : out std_logic;

    -- Host write W (row-major: addr = o*N_IN + k)
    w_we   : in  std_logic;
    w_addr : in  unsigned(31 downto 0);
    w_din  : in  signed(DW-1 downto 0);

    -- Host write X (addr = k)
    x_we   : in  std_logic;
    x_addr : in  unsigned(31 downto 0);
    x_din  : in  signed(DW-1 downto 0);

    -- Host write B (addr = o)
    b_we   : in  std_logic;
    b_addr : in  unsigned(31 downto 0);
    b_din  : in  signed(DW-1 downto 0);

    -- Host read Y (addr = o)
    y_re   : in  std_logic;
    y_addr : in  unsigned(31 downto 0);
    y_dout : out signed(DW-1 downto 0);
    y_rdy  : out std_logic
  );
end entity;

architecture rtl of dense_engine is
  ---------------------------------------------------------------------------
  -- Constants
  ---------------------------------------------------------------------------
  constant DEPTH_W : natural := N_IN * N_OUT;
  constant AW_W    : natural := aw_min1(DEPTH_W);
  constant AW_X    : natural := aw_min1(N_IN);
  constant AW_Y    : natural := aw_min1(N_OUT);
  constant AW_B    : natural := AW_Y;

  ---------------------------------------------------------------------------
  -- Components
  ---------------------------------------------------------------------------
  component bram_dp
    generic ( AW:natural:=10; DW:natural:=16 );
    port (
      clk   : in  std_logic;
      ena   : in  std_logic := '1';
      a_we  : in  std_logic;
      a_addr: in  unsigned(AW-1 downto 0);
      a_din : in  signed(DW-1 downto 0);
      a_dout: out signed(DW-1 downto 0);
      enb   : in  std_logic := '1';
      b_we  : in  std_logic;
      b_addr: in  unsigned(AW-1 downto 0);
      b_din : in  signed(DW-1 downto 0);
      b_dout: out signed(DW-1 downto 0)
    );
  end component;

  component mac_lane
    generic ( DW:natural:=16; ACCW:natural:=40 );
    port (
      clk   : in  std_logic;
      rst   : in  std_logic;
      clear : in  std_logic;
      en    : in  std_logic;
      a_in  : in  signed(DW-1 downto 0);
      b_in  : in  signed(DW-1 downto 0);
      acc_o : out signed(ACCW-1 downto 0)
    );
  end component;

  ---------------------------------------------------------------------------
  -- Signals
  ---------------------------------------------------------------------------
  -- compute-side
  signal W_b_addr : unsigned(AW_W-1 downto 0);
  signal W_b_dout : signed(DW-1 downto 0);
  signal X_b_addr : unsigned(AW_X-1 downto 0);
  signal X_b_dout : signed(DW-1 downto 0);
  signal B_b_addr : unsigned(AW_B-1 downto 0);
  signal B_b_dout : signed(DW-1 downto 0);
  signal Y_a_we   : std_logic;
  signal Y_a_addr : unsigned(AW_Y-1 downto 0);
  signal Y_a_din  : signed(DW-1 downto 0);
  signal Y_b_dout : signed(DW-1 downto 0);

  -- host-side address slices
  signal W_a_addr_s : unsigned(AW_W-1 downto 0);
  signal X_a_addr_s : unsigned(AW_X-1 downto 0);
  signal B_a_addr_s : unsigned(AW_B-1 downto 0);
  signal Y_b_addr_s : unsigned(AW_Y-1 downto 0);

  type state_t is (S_IDLE, S_PREP, S_ACCUM, S_FLUSH, S_POST, S_NEXT, S_DONE);
  signal st       : state_t;
  signal k        : unsigned(AW_X-1 downto 0);
  signal o        : unsigned(AW_Y-1 downto 0);
  signal clear_mac, en_mac, warmup : std_logic := '0';
  signal acc_val  : signed(ACCW-1 downto 0);
  signal y_re_d   : std_logic := '0';
  constant ZERO_DW : signed(DW-1 downto 0) := (others => '0');

begin
  ---------------------------------------------------------------------------
  -- Address slicing (replaces trunc_addr calls)
  ---------------------------------------------------------------------------
  W_a_addr_s <= w_addr(AW_W-1 downto 0);
  X_a_addr_s <= x_addr(AW_X-1 downto 0);
  B_a_addr_s <= b_addr(AW_B-1 downto 0);
  Y_b_addr_s <= y_addr(AW_Y-1 downto 0);

  ---------------------------------------------------------------------------
  -- Memories
  ---------------------------------------------------------------------------
  W_mem: bram_dp
    generic map (AW=>AW_W, DW=>DW)
    port map (
      clk=>clk, ena=>'1',
      a_we=>w_we, a_addr=>W_a_addr_s, a_din=>w_din, a_dout=>open,
      enb=>'1', b_we=>'0', b_addr=>W_b_addr, b_din=>(others=>'0'), b_dout=>W_b_dout
    );

  X_mem: bram_dp
    generic map (AW=>AW_X, DW=>DW)
    port map (
      clk=>clk, ena=>'1',
      a_we=>x_we, a_addr=>X_a_addr_s, a_din=>x_din, a_dout=>open,
      enb=>'1', b_we=>'0', b_addr=>X_b_addr, b_din=>(others=>'0'), b_dout=>X_b_dout
    );

  B_mem: bram_dp
    generic map (AW=>AW_B, DW=>DW)
    port map (
      clk=>clk, ena=>'1',
      a_we=>b_we, a_addr=>B_a_addr_s, a_din=>b_din, a_dout=>open,
      enb=>'1', b_we=>'0', b_addr=>B_b_addr, b_din=>(others=>'0'), b_dout=>B_b_dout
    );

  Y_mem: bram_dp
    generic map (AW=>AW_Y, DW=>DW)
    port map (
      clk=>clk, ena=>'1',
      a_we=>Y_a_we, a_addr=>Y_a_addr, a_din=>Y_a_din, a_dout=>open,
      enb=>'1', b_we=>'0', b_addr=>Y_b_addr_s, b_din=>(others=>'0'), b_dout=>Y_b_dout
    );

  ---------------------------------------------------------------------------
  -- Read handshake
  ---------------------------------------------------------------------------
  process(clk)
  begin
    if rising_edge(clk) then
      y_re_d <= y_re;
    end if;
  end process;
  y_rdy  <= y_re_d;
  y_dout <= Y_b_dout;

  ---------------------------------------------------------------------------
  -- MAC
  ---------------------------------------------------------------------------
  U_MAC: mac_lane
    generic map (DW=>DW, ACCW=>ACCW)
    port map (
      clk=>clk, rst=>rst, clear=>clear_mac, en=>en_mac,
      a_in=>W_b_dout, b_in=>X_b_dout, acc_o=>acc_val
    );

  busy <= '1' when st /= S_IDLE else '0';
  done <= '1' when st = S_DONE  else '0';

  ---------------------------------------------------------------------------
  -- FSM
  ---------------------------------------------------------------------------
  process(clk)
    variable waddr_v : unsigned(AW_W-1 downto 0);
  begin
    if rising_edge(clk) then
      if rst='1' then
        st <= S_IDLE;
        k  <= (others=>'0');
        o  <= (others=>'0');
        clear_mac <= '0';
        en_mac    <= '0';
        warmup    <= '0';
        Y_a_we    <= '0';
        Y_a_addr  <= (others=>'0');
        Y_a_din   <= (others=>'0');
        X_b_addr  <= (others=>'0');
        W_b_addr  <= (others=>'0');
        B_b_addr  <= (others=>'0');
      else
        clear_mac <= '0';
        en_mac    <= '0';
        Y_a_we    <= '0';

        case st is
          when S_IDLE =>
            if start='1' then
              k <= (others=>'0');
              o <= (others=>'0');
              warmup <= '0';
              st <= S_PREP;
            end if;

          when S_PREP =>
            clear_mac <= '1';
            k <= (others=>'0');
            warmup <= '0';
            X_b_addr <= (others=>'0');
            waddr_v := to_unsigned(to_integer(o) * N_IN, AW_W);
            W_b_addr <= waddr_v;
            B_b_addr <= o;
            st <= S_ACCUM;

          when S_ACCUM =>
            if warmup='1' then
              en_mac <= '1';
            else
              warmup <= '1';
            end if;

            if k = to_unsigned(N_IN-1, k'length) then
              st <= S_FLUSH;
            else
              k <= k + 1;
              X_b_addr <= k + 1;
              waddr_v := to_unsigned(to_integer(o) * N_IN, AW_W);
              W_b_addr <= waddr_v + resize(k + 1, AW_W);
            end if;

          when S_FLUSH =>
            en_mac <= '1';
            st <= S_POST;

          when S_POST =>
            Y_a_we   <= '1';
            Y_a_addr <= o;
            if HAVE_BIAS then
              Y_a_din <= finalize_acc(acc_val, B_b_dout, true, FRAC_BITS, DW, HAVE_RELU);
            else
              Y_a_din <= finalize_acc(acc_val, ZERO_DW, false, FRAC_BITS, DW, HAVE_RELU);
            end if;
            st <= S_NEXT;

          when S_NEXT =>
            if o = to_unsigned(N_OUT-1, o'length) then
              st <= S_DONE;
            else
              o <= o + 1;
              k <= (others=>'0');
              warmup <= '0';
              X_b_addr <= (others=>'0');
              waddr_v := to_unsigned(to_integer(o + 1) * N_IN, AW_W);
              W_b_addr <= waddr_v;
              B_b_addr <= o + 1;
              st <= S_PREP;
            end if;

          when S_DONE =>
            st <= S_IDLE;

          when others =>
            st <= S_IDLE;
        end case;
      end if;
    end if;
  end process;
end architecture;
