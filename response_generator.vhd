library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.response_pkg.all;

entity response_generator is
    port (
        clk           : in  std_logic;
        trigger       : in  std_logic;
        results_in    : in  array_of_results;
        count_in      : in  integer range 0 to 16;
        global_err_in : in  integer range 0 to 7;
        tx_busy       : in  std_logic;
        tx_data       : out std_logic_vector(7 downto 0);
        tx_send       : out std_logic;
        busy          : out std_logic
    );
end entity;

architecture rtl of response_generator is
    type state_t is (IDLE, GLOBAL_SEND,
                     LOAD_ENTRY, SEND_PIN, SEND_SEP, SEND_CR, SEND_LF,
                     WAIT_TX_START, WAIT_TX_END);
    type retstate_t is (RET_NEXT_CHAR, RET_NEXT_ENTRY, RET_SEND_LF,
                        RET_GLOBAL_NEXT, RET_IDLE);

    signal state     : state_t := IDLE;
    signal ret_state : retstate_t := RET_IDLE;

    signal entry_idx : integer range 0 to 16 := 0;
    signal char_idx  : integer range 0 to 15 := 0;
    signal entry_len : integer range 0 to 15 := 0;

    signal cur_d_a : std_logic_vector(7 downto 0) := x"30";
    signal cur_d_b : std_logic_vector(7 downto 0) := x"30";
    signal cur_d_c : std_logic_vector(7 downto 0) := x"30";
    signal cur_dig : integer range 2 to 3 := 2;
    signal cur_ok  : std_logic := '0';
    signal cur_err : integer range 0 to 7 := 0;

    signal cnt_total : integer range 0 to 16 := 0;
    signal gerr_snap : integer range 0 to 7 := 0;

    function digit_to_ascii(d : integer) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned(d + 48, 8));
    end function;
begin
    busy <= '0' when state = IDLE else '1';

    process(clk)
        variable cur_byte : std_logic_vector(7 downto 0);
        variable body_idx : integer;
    begin
        if rising_edge(clk) then
            tx_send <= '0';

            case state is
                when IDLE =>
                    if trigger = '1' then
                        if global_err_in /= 0 then
                            -- Mode erreur globale : "NOK-E\r\n"
                            gerr_snap <= global_err_in;
                            char_idx  <= 0;
                            state     <= GLOBAL_SEND;
                        elsif count_in > 0 then
                            entry_idx <= 0;
                            cnt_total <= count_in;
                            state     <= LOAD_ENTRY;
                        end if;
                    end if;

                when GLOBAL_SEND =>
                    case char_idx is
                        when 0      => cur_byte := x"4E";  -- 'N'
                        when 1      => cur_byte := x"4F";  -- 'O'
                        when 2      => cur_byte := x"4B";  -- 'K'
                        when 3      => cur_byte := x"2D";  -- '-'
                        when 4      => cur_byte := digit_to_ascii(gerr_snap);
                        when 5      => cur_byte := x"0D";  -- CR
                        when others => cur_byte := x"0A";  -- LF
                    end case;
                    tx_data <= cur_byte;
                    tx_send <= '1';
                    if char_idx = 6 then
                        ret_state <= RET_IDLE;
                    else
                        ret_state <= RET_GLOBAL_NEXT;
                    end if;
                    state <= WAIT_TX_START;

                when LOAD_ENTRY =>
                    cur_d_a <= results_in(entry_idx).d_a;
                    cur_d_b <= results_in(entry_idx).d_b;
                    cur_d_c <= results_in(entry_idx).d_c;
                    cur_dig <= results_in(entry_idx).digits;
                    cur_ok  <= results_in(entry_idx).ok;
                    cur_err <= results_in(entry_idx).err;
                    if results_in(entry_idx).ok = '1' then
                        if results_in(entry_idx).digits = 2 then
                            entry_len <= 5;
                        else
                            entry_len <= 6;
                        end if;
                    else
                        if results_in(entry_idx).digits = 2 then
                            entry_len <= 8;
                        else
                            entry_len <= 9;
                        end if;
                    end if;
                    char_idx <= 0;
                    state    <= SEND_PIN;

                when SEND_PIN =>
                    if cur_dig = 2 then
                        case char_idx is
                            when 0 => cur_byte := cur_d_a;
                            when 1 => cur_byte := cur_d_b;
                            when 2 => cur_byte := x"3A";
                            when others =>
                                body_idx := char_idx - 3;
                                if cur_ok = '1' then
                                    case body_idx is
                                        when 0      => cur_byte := x"4F";
                                        when others => cur_byte := x"4B";
                                    end case;
                                else
                                    case body_idx is
                                        when 0      => cur_byte := x"4E";
                                        when 1      => cur_byte := x"4F";
                                        when 2      => cur_byte := x"4B";
                                        when 3      => cur_byte := x"2D";
                                        when others => cur_byte := digit_to_ascii(cur_err);
                                    end case;
                                end if;
                        end case;
                    else
                        case char_idx is
                            when 0 => cur_byte := cur_d_a;
                            when 1 => cur_byte := cur_d_b;
                            when 2 => cur_byte := cur_d_c;
                            when 3 => cur_byte := x"3A";
                            when others =>
                                body_idx := char_idx - 4;
                                if cur_ok = '1' then
                                    case body_idx is
                                        when 0      => cur_byte := x"4F";
                                        when others => cur_byte := x"4B";
                                    end case;
                                else
                                    case body_idx is
                                        when 0      => cur_byte := x"4E";
                                        when 1      => cur_byte := x"4F";
                                        when 2      => cur_byte := x"4B";
                                        when 3      => cur_byte := x"2D";
                                        when others => cur_byte := digit_to_ascii(cur_err);
                                    end case;
                                end if;
                        end case;
                    end if;
                    tx_data   <= cur_byte;
                    tx_send   <= '1';
                    ret_state <= RET_NEXT_CHAR;
                    state     <= WAIT_TX_START;

                when SEND_SEP =>
                    tx_data   <= x"2C";
                    tx_send   <= '1';
                    ret_state <= RET_NEXT_ENTRY;
                    state     <= WAIT_TX_START;

                when SEND_CR =>
                    tx_data   <= x"0D";
                    tx_send   <= '1';
                    ret_state <= RET_SEND_LF;
                    state     <= WAIT_TX_START;

                when SEND_LF =>
                    tx_data   <= x"0A";
                    tx_send   <= '1';
                    ret_state <= RET_IDLE;
                    state     <= WAIT_TX_START;

                when WAIT_TX_START =>
                    if tx_busy = '1' then
                        state <= WAIT_TX_END;
                    end if;

                when WAIT_TX_END =>
                    if tx_busy = '0' then
                        case ret_state is
                            when RET_NEXT_CHAR =>
                                if char_idx + 1 = entry_len then
                                    if entry_idx + 1 = cnt_total then
                                        state <= SEND_CR;
                                    else
                                        state <= SEND_SEP;
                                    end if;
                                else
                                    char_idx <= char_idx + 1;
                                    state    <= SEND_PIN;
                                end if;
                            when RET_NEXT_ENTRY =>
                                entry_idx <= entry_idx + 1;
                                state     <= LOAD_ENTRY;
                            when RET_SEND_LF =>
                                state <= SEND_LF;
                            when RET_GLOBAL_NEXT =>
                                char_idx <= char_idx + 1;
                                state    <= GLOBAL_SEND;
                            when RET_IDLE =>
                                state <= IDLE;
                        end case;
                    end if;
            end case;
        end if;
    end process;
end architecture;