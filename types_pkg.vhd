library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

package types_pkg is
    type result_record is record
        pin : integer range 0 to 102;
        ok  : std_logic;
        err : integer range 0 to 7;
    end record;
    
    type array_of_results is array (0 to 15) of result_record;
end package;