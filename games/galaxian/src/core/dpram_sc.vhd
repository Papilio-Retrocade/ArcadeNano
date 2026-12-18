-- Dual port RAM, both ports on the same clock; port B is read only (wren_b / data_b ignored).
-- Built from two simple dual port RAMs, the second one holding inverted data so that the synthesis
-- tool cannot merge them into a true dual port RAM (Gowin PnR rejects the read-before-write mode
-- it would choose for that).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity dpram_sc is
  generic (addr_width_g : integer := 8; data_width_g : integer := 8);
  port (
    clock     : in std_logic;
    address_a : in std_logic_vector(addr_width_g-1 downto 0);
    address_b : in std_logic_vector(addr_width_g-1 downto 0);
    data_a    : in std_logic_vector(data_width_g-1 downto 0);
    data_b    : in std_logic_vector(data_width_g-1 downto 0);
    enable_a  : in std_logic := '1';
    enable_b  : in std_logic := '1';
    wren_a    : in std_logic := '0';
    wren_b    : in std_logic := '0';
    q_a       : out std_logic_vector(data_width_g-1 downto 0);
    q_b       : out std_logic_vector(data_width_g-1 downto 0));
end dpram_sc;
architecture rtl of dpram_sc is
  type ram_t is array (0 to 2**addr_width_g-1) of std_logic_vector(data_width_g-1 downto 0);
  signal ram1, ram2 : ram_t := (others => (others => '0'));
  signal r1, r2 : std_logic_vector(data_width_g-1 downto 0);
begin
  process(clock) begin
    if rising_edge(clock) then
      if wren_a = '1' then
        ram1(to_integer(unsigned(address_a))) <= data_a;
        ram2(to_integer(unsigned(address_a))) <= not data_a;
      end if;
      r1 <= ram1(to_integer(unsigned(address_a)));
      r2 <= ram2(to_integer(unsigned(address_b)));
    end if;
  end process;
  q_a <= r1;
  q_b <= not r2;
end rtl;
