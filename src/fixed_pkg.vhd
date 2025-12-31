library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package fixed_pkg is
  function clog2(n : natural) return natural;
  function sat_to_dw(val : signed; DW : natural) return signed;

  -- NEW: address width helper (at least 1)
  function aw_min1(n : natural) return natural;

  function finalize_acc(
    acc        : signed;
    bias       : signed;
    use_bias   : boolean;
    frac_bits  : natural;
    DW         : natural;
    relu       : boolean
  ) return signed;
end package;

package body fixed_pkg is
  function clog2(n : natural) return natural is
    variable v : natural := n - 1;
    variable r : natural := 0;
  begin
    while v > 0 loop
      v := v / 2;
      r := r + 1;
    end loop;
    return r;
  end function;

  function sat_to_dw(val : signed; DW : natural) return signed is
    variable vmax : signed(val'length-1 downto 0);
    variable vmin : signed(val'length-1 downto 0);
    variable outw : signed(DW-1 downto 0);
  begin
    vmax := resize(to_signed(2**(DW-1)-1, val'length), val'length);
    vmin := resize(to_signed(-2**(DW-1),   val'length), val'length);
    if val > vmax then
      outw := to_signed(2**(DW-1)-1, DW);
    elsif val < vmin then
      outw := to_signed(-2**(DW-1),  DW);
    else
      outw := resize(val, DW);
    end if;
    return outw;
  end function;

  -- NEW: ensure address width >= 1 (Quartus/VHDL-93 friendly)
  function aw_min1(n : natural) return natural is
    variable c : natural;
  begin
    if n <= 1 then
      return 1;
    else
      c := clog2(n);
      if c = 0 then
        return 1;
      else
        return c;
      end if;
    end if;
  end function;

  function finalize_acc(
    acc        : signed;
    bias       : signed;
    use_bias   : boolean;
    frac_bits  : natural;
    DW         : natural;
    relu       : boolean
  ) return signed is
    variable tmp      : signed(acc'length-1 downto 0) := acc;
    variable bias_ext : signed(acc'length-1 downto 0);
    variable rounded  : signed(acc'length-1 downto 0);
    variable shifted  : signed(acc'length-1 downto 0);
    variable outw     : signed(DW-1 downto 0);
  begin
    if use_bias then
      bias_ext := resize(shift_left(bias, frac_bits), acc'length);
      tmp := tmp + bias_ext;
    end if;
    rounded := tmp + to_signed(2**(frac_bits-1), acc'length);
    shifted := shift_right(rounded, frac_bits);
    outw := sat_to_dw(shifted, DW);
    if relu and outw(outw'high)='1' then
      outw := (others => '0');
    end if;
    return outw;
  end function;
end package body;
