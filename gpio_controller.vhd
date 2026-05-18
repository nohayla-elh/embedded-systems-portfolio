library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity gpio_controller is
    port (
        clk         : in  std_logic;
        pin_in      : in  integer range 0 to 102;
        val_in      : in  std_logic;
        cmd_valid   : in  std_logic;
        
        pins_out    : out std_logic_vector(102 downto 0)
    );
end entity;

architecture rtl of gpio_controller is
    signal pins_reg : std_logic_vector(102 downto 0) := (others => '0');
begin
    pins_out <= pins_reg;

    process(clk)
    begin
        if rising_edge(clk) then
            if cmd_valid = '1' and pin_in <= 102 then
                pins_reg(pin_in) <= val_in;
            end if;
        end if;
    end process;
end architecture;