library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity cmd_parser is
    port (
        clk         : in  std_logic;
        data_in     : in  std_logic_vector(7 downto 0);
        data_valid  : in  std_logic;

        -- Vers gpio_controller
        pin_out     : out integer range 0 to 102;
        val_out     : out std_logic;
        cmd_valid   : out std_logic;     -- pulse 1 cycle si commande OK

        -- Vers response_generator
        resp_trig   : out std_logic;     -- pulse 1 cycle pour declencher la reponse
        resp_pin    : out integer range 0 to 999;  -- pin a renvoyer (peut etre invalide)
        resp_digits : out integer range 2 to 3;    -- nb de chiffres a emettre (2 ou 3)
        resp_ok     : out std_logic;     -- 1 = OK, 0 = NOK
        resp_err    : out integer range 0 to 7     -- code erreur si NOK
    );
end entity;

architecture rtl of cmd_parser is
    type state_t is (WAIT_START, DIGIT1, DIGIT2, DIGIT3_OR_COLON, WAIT_VAL, WAIT_END);
    signal ps_state  : state_t := WAIT_START;

    signal pend_idx   : integer range 0 to 999 := 0;  -- jusqu'a 3 chiffres avant validation
    signal pend_val   : std_logic := '0';
    signal pend_dig   : integer range 2 to 3 := 2;    -- nb de chiffres lus
    signal error_reg  : integer range 0 to 7 := 0;    -- 0=OK, 1=format, 2=plage, 3=val

    -- Timeout: 100 ms @ 26.6 MHz = 2 660 000 cycles
    constant TIMEOUT_MAX : integer := 2_660_000;
    signal tmo_cnt   : integer range 0 to TIMEOUT_MAX := 0;
    signal tmo_arm   : std_logic := '0';   -- 1 quand on est au milieu d'une commande
begin
    process(clk)
    begin
        if rising_edge(clk) then
            -- Defaut: pulses a 0
            cmd_valid <= '0';
            resp_trig <= '0';

            -- Compteur de timeout
            if tmo_arm = '1' then
                if data_valid = '1' then
                    tmo_cnt <= 0;   -- reset a chaque octet recu
                elsif tmo_cnt = TIMEOUT_MAX then
                    -- Timeout atteint: on emet NOK-4 et on reset
                    resp_trig   <= '1';
                    resp_pin    <= pend_idx;
                    resp_digits <= pend_dig;
                    resp_ok     <= '0';
                    resp_err    <= 4;
                    ps_state    <= WAIT_START;
                    tmo_arm     <= '0';
                    tmo_cnt     <= 0;
                else
                    tmo_cnt <= tmo_cnt + 1;
                end if;
            end if;

            if data_valid = '1' then
                case ps_state is

                    when WAIT_START =>
                        if data_in = x"28" then            -- '('
                            pend_idx  <= 0;
                            pend_dig  <= 2;
                            error_reg <= 0;
                            tmo_arm   <= '1';
                            tmo_cnt   <= 0;
                            ps_state  <= DIGIT1;
                        end if;
                        -- tout le reste est ignore en attente de '('

                    when DIGIT1 =>
                        if data_in >= x"30" and data_in <= x"39" then
                            pend_idx <= to_integer(unsigned(data_in)) - 48;
                            ps_state <= DIGIT2;
                        else
                            error_reg <= 1;
                            ps_state  <= WAIT_END;
                        end if;

                    when DIGIT2 =>
                        if data_in >= x"30" and data_in <= x"39" then
                            pend_idx <= pend_idx * 10 + (to_integer(unsigned(data_in)) - 48);
                            ps_state <= DIGIT3_OR_COLON;
                        else
                            error_reg <= 1;
                            ps_state  <= WAIT_END;
                        end if;

                    when DIGIT3_OR_COLON =>
                        if data_in = x"3A" then            -- ':'  -> pin a 2 chiffres
                            pend_dig <= 2;
                            ps_state <= WAIT_VAL;
                        elsif data_in >= x"30" and data_in <= x"39" then
                            -- 3eme chiffre
                            pend_idx <= pend_idx * 10 + (to_integer(unsigned(data_in)) - 48);
                            pend_dig <= 3;
                            ps_state <= WAIT_VAL;
                        else
                            error_reg <= 1;
                            ps_state  <= WAIT_END;
                        end if;

                    when WAIT_VAL =>
                        if data_in = x"3A" then            -- ':' apres 3 chiffres
                            null;  -- on accepte le ':' attendu apres le 3eme chiffre
                        elsif data_in = x"30" then         -- '0'
                            pend_val <= '0';
                            ps_state <= WAIT_END;
                        elsif data_in = x"31" then         -- '1'
                            pend_val <= '1';
                            ps_state <= WAIT_END;
                        else
                            error_reg <= 3;
                            ps_state  <= WAIT_END;
                        end if;

                    when WAIT_END =>
                        if data_in = x"29" then            -- ')'
                            -- Determine OK/NOK et code erreur final
                            resp_trig   <= '1';
                            resp_pin    <= pend_idx;
                            resp_digits <= pend_dig;
                            if error_reg = 0 then
                                if pend_idx > 102 then
                                    resp_ok  <= '0';
                                    resp_err <= 2;
                                else
                                    -- Tout va bien: on applique la commande
                                    cmd_valid <= '1';
                                    resp_ok   <= '1';
                                    resp_err  <= 0;
                                end if;
                            else
                                resp_ok  <= '0';
                                resp_err <= error_reg;
                            end if;
                            ps_state <= WAIT_START;
                            tmo_arm  <= '0';
                            tmo_cnt  <= 0;
                        end if;
                        -- tout autre caractere reste ignore jusqu'a ')'
                end case;
            end if;
        end if;
    end process;

    pin_out <= pend_idx when pend_idx <= 102 else 0;
    val_out <= pend_val;
end architecture;