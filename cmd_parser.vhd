library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.response_pkg.all;

entity cmd_parser is
    port (
        clk        : in  std_logic;
        data_in    : in  std_logic_vector(7 downto 0);
        data_valid : in  std_logic;
        -- Vers gpio_controller : on pulse cmd_valid pour chaque sous-cmd OK
        pin_out    : out integer range 0 to 102;
        val_out    : out std_logic;
        cmd_valid  : out std_logic;
        -- Vers response_generator
        resp_trig    : out std_logic;
        resp_count   : out integer range 0 to 16;
        resp_results : out array_of_results;
        resp_busy    : in  std_logic
    );
end entity;

architecture rtl of cmd_parser is
    type state_t is (WAIT_START, DIGIT1, DIGIT2, DIGIT3_OR_COLON,
                     WAIT_VAL, AFTER_VAL, SKIP_SUB, APPLY_GPIO, WAIT_RESP);
    signal ps_state : state_t := WAIT_START;

    -- Sous-commande en cours
    signal pend_idx  : integer range 0 to 999 := 0;
    signal pend_val  : std_logic := '0';
    signal pend_dig  : integer range 2 to 3 := 2;
    signal pend_d_a  : std_logic_vector(7 downto 0) := x"30";
    signal pend_d_b  : std_logic_vector(7 downto 0) := x"30";
    signal pend_d_c  : std_logic_vector(7 downto 0) := x"30";
    signal error_reg : integer range 0 to 7 := 0;

    -- Buffer batch
    constant EMPTY_REC : result_record := (
        pin => 0, val => '0',
        d_a => x"30", d_b => x"30", d_c => x"30",
        digits => 2, ok => '0', err => 0
    );
    signal batch       : array_of_results := (others => EMPTY_REC);
    signal bcount      : integer range 0 to 16 := 0;
    signal apply_idx   : integer range 0 to 16 := 0;
    signal resp_cnt_r  : integer range 0 to 16 := 0;

    -- Sorties registrees pour pin/val
    signal pin_out_r : integer range 0 to 102 := 0;
    signal val_out_r : std_logic := '0';

    -- Timeout 100 ms @ 26.6 MHz
    constant TIMEOUT_MAX : integer := 2_660_000;
    signal tmo_cnt : integer range 0 to TIMEOUT_MAX := 0;
    signal tmo_arm : std_logic := '0';
begin
    process(clk)
    begin
        if rising_edge(clk) then
            -- Defauts (pulses)
            cmd_valid <= '0';
            resp_trig <= '0';

            -- Compteur timeout
            if tmo_arm = '1' then
                if data_valid = '1' then
                    tmo_cnt <= 0;
                elsif tmo_cnt = TIMEOUT_MAX then
                    -- Timeout: commit la sous-cmd en cours en NOK-4 et termine
                    if bcount < 16 then
                        batch(bcount) <= (
                            pin => pend_idx, val => pend_val,
                            d_a => pend_d_a, d_b => pend_d_b, d_c => pend_d_c,
                            digits => pend_dig, ok => '0', err => 4
                        );
                        resp_cnt_r <= bcount + 1;
                    else
                        resp_cnt_r <= 16;
                    end if;
                    apply_idx <= 0;
                    ps_state  <= APPLY_GPIO;
                    tmo_arm   <= '0';
                    tmo_cnt   <= 0;
                else
                    tmo_cnt <= tmo_cnt + 1;
                end if;
            end if;

            case ps_state is

                when WAIT_START =>
                    if data_valid = '1' and data_in = x"28" then  -- '('
                        pend_idx  <= 0;
                        pend_dig  <= 2;
                        error_reg <= 0;
                        pend_d_a  <= x"30";
                        pend_d_b  <= x"30";
                        pend_d_c  <= x"30";
                        bcount    <= 0;
                        tmo_arm   <= '1';
                        tmo_cnt   <= 0;
                        ps_state  <= DIGIT1;
                    end if;

                when DIGIT1 =>
                    if data_valid = '1' then
                        if data_in >= x"30" and data_in <= x"39" then
                            pend_idx <= to_integer(unsigned(data_in)) - 48;
                            pend_d_a <= data_in;
                            ps_state <= DIGIT2;
                        else
                            error_reg <= 1;
                            ps_state  <= SKIP_SUB;
                        end if;
                    end if;

                when DIGIT2 =>
                    if data_valid = '1' then
                        if data_in >= x"30" and data_in <= x"39" then
                            pend_idx <= pend_idx * 10 + (to_integer(unsigned(data_in)) - 48);
                            pend_d_b <= data_in;
                            ps_state <= DIGIT3_OR_COLON;
                        else
                            error_reg <= 1;
                            ps_state  <= SKIP_SUB;
                        end if;
                    end if;

                when DIGIT3_OR_COLON =>
                    if data_valid = '1' then
                        if data_in = x"3A" then  -- ':'
                            pend_dig <= 2;
                            ps_state <= WAIT_VAL;
                        elsif data_in >= x"30" and data_in <= x"39" then
                            pend_idx <= pend_idx * 10 + (to_integer(unsigned(data_in)) - 48);
                            pend_d_c <= data_in;
                            pend_dig <= 3;
                            ps_state <= WAIT_VAL;
                        else
                            error_reg <= 1;
                            ps_state  <= SKIP_SUB;
                        end if;
                    end if;

                when WAIT_VAL =>
                    if data_valid = '1' then
                        if data_in = x"3A" then
                            null;  -- ':' apres 3 chiffres, accepte
                        elsif data_in = x"30" then
                            pend_val <= '0';
                            ps_state <= AFTER_VAL;
                        elsif data_in = x"31" then
                            pend_val <= '1';
                            ps_state <= AFTER_VAL;
                        else
                            error_reg <= 3;
                            ps_state  <= SKIP_SUB;
                        end if;
                    end if;

                when AFTER_VAL =>
                    if data_valid = '1' then
                        if data_in = x"2C" or data_in = x"29" then  -- ',' ou ')'
                            -- Commit la sous-cmd dans le batch
                            if bcount < 16 then
                                if error_reg = 0 then
                                    if pend_idx > 102 then
                                        batch(bcount) <= (
                                            pin => pend_idx, val => pend_val,
                                            d_a => pend_d_a, d_b => pend_d_b, d_c => pend_d_c,
                                            digits => pend_dig, ok => '0', err => 2
                                        );
                                    else
                                        batch(bcount) <= (
                                            pin => pend_idx, val => pend_val,
                                            d_a => pend_d_a, d_b => pend_d_b, d_c => pend_d_c,
                                            digits => pend_dig, ok => '1', err => 0
                                        );
                                    end if;
                                else
                                    batch(bcount) <= (
                                        pin => pend_idx, val => pend_val,
                                        d_a => pend_d_a, d_b => pend_d_b, d_c => pend_d_c,
                                        digits => pend_dig, ok => '0', err => error_reg
                                    );
                                end if;
                                bcount <= bcount + 1;
                            end if;

                            if data_in = x"2C" then
                                -- Virgule: prepare la sous-cmd suivante
                                pend_idx  <= 0;
                                pend_dig  <= 2;
                                error_reg <= 0;
                                pend_d_a  <= x"30";
                                pend_d_b  <= x"30";
                                pend_d_c  <= x"30";
                                ps_state  <= DIGIT1;
                            else
                                -- ')' : fin de trame
                                if bcount < 16 then
                                    resp_cnt_r <= bcount + 1;
                                else
                                    resp_cnt_r <= 16;
                                end if;
                                apply_idx <= 0;
                                ps_state  <= APPLY_GPIO;
                                tmo_arm   <= '0';
                                tmo_cnt   <= 0;
                            end if;
                        end if;
                        -- autres caracteres ignores
                    end if;

                when SKIP_SUB =>
                    -- Erreur de format: on attend ',' ou ')' en commitant la sous-cmd en NOK
                    if data_valid = '1' then
                        if data_in = x"2C" or data_in = x"29" then
                            if bcount < 16 then
                                batch(bcount) <= (
                                    pin => pend_idx, val => pend_val,
                                    d_a => pend_d_a, d_b => pend_d_b, d_c => pend_d_c,
                                    digits => pend_dig, ok => '0', err => error_reg
                                );
                                bcount <= bcount + 1;
                            end if;

                            if data_in = x"2C" then
                                pend_idx  <= 0;
                                pend_dig  <= 2;
                                error_reg <= 0;
                                pend_d_a  <= x"30";
                                pend_d_b  <= x"30";
                                pend_d_c  <= x"30";
                                ps_state  <= DIGIT1;
                            else
                                if bcount < 16 then
                                    resp_cnt_r <= bcount + 1;
                                else
                                    resp_cnt_r <= 16;
                                end if;
                                apply_idx <= 0;
                                ps_state  <= APPLY_GPIO;
                                tmo_arm   <= '0';
                                tmo_cnt   <= 0;
                            end if;
                        end if;
                    end if;

                when APPLY_GPIO =>
                    -- Applique sequentiellement chaque sous-cmd OK (1 cycle par pin)
                    if apply_idx = resp_cnt_r then
                        resp_trig <= '1';
                        ps_state  <= WAIT_RESP;
                    else
                        if batch(apply_idx).ok = '1' and batch(apply_idx).pin <= 102 then
                            pin_out_r <= batch(apply_idx).pin;
                            val_out_r <= batch(apply_idx).val;
                            cmd_valid <= '1';
                        end if;
                        apply_idx <= apply_idx + 1;
                    end if;

                when WAIT_RESP =>
                    -- Attend que la reponse soit terminee avant d'accepter une nouvelle trame
                    if resp_busy = '0' then
                        ps_state <= WAIT_START;
                    end if;

            end case;
        end if;
    end process;

    pin_out      <= pin_out_r;
    val_out      <= val_out_r;
    resp_results <= batch;
    resp_count   <= resp_cnt_r;
end architecture;