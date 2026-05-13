library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

package response_pkg is
    type result_record is record
        pin    : integer range 0 to 999;          -- pin (peut depasser 102 si erreur de plage)
        val    : std_logic;                       -- valeur a appliquer (0 ou 1)
        d_a    : std_logic_vector(7 downto 0);    -- 1er chiffre ASCII tel que recu
        d_b    : std_logic_vector(7 downto 0);    -- 2eme chiffre ASCII
        d_c    : std_logic_vector(7 downto 0);    -- 3eme chiffre ASCII (si pin 3 chiffres)
        digits : integer range 2 to 3;            -- nb de chiffres du pin
        ok     : std_logic;                       -- 1 = OK, 0 = NOK
        err    : integer range 0 to 7;            -- code d'erreur si NOK
    end record;

    type array_of_results is array (0 to 15) of result_record;
end package;