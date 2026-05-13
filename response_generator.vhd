library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity response_generator is
    port (
        clk        : in  std_logic;
        trigger    : in  std_logic;
        pin_in     : in  integer range 0 to 999;
        digits_in  : in  integer range 2 to 3;
        ok_in      : in  std_logic;
        err_in     : in  integer range 0 to 7;
        tx_busy    : in  std_logic;

        tx_data    : out std_logic_vector(7 downto 0);
        tx_send    : out std_logic
    );
end entity;

architecture rtl of response_generator is
    -- Format reponse:
    --   OK : "PP:OK\r\n"      ou "PPP:OK\r\n"     (6 ou 7 octets)
    --   NOK: "PP:NOK-E\r\n"   ou "PPP:NOK-E\r\n"  (9 ou 10 octets)
    -- Indices fixes:
    --   pin 2 chiffres: idx 0..1 = pin, 2 = ':', 3.. = corps
    --   pin 3 chiffres: idx 0..2 = pin, 3 = ':', 4.. = corps

    type state_t is (IDLE, SEND_BYTE, WAIT_START, WAIT_END, NEXT_IDX);
    signal state    : state_t := IDLE;
    signal idx      : integer range 0 to 15 := 0;
    signal max_idx  : integer range 0 to 15 := 0;

    -- Snapshot
    signal s_pin    : integer range 0 to 999 := 0;
    signal s_dig    : integer range 2 to 3 := 2;
    signal s_ok     : std_logic := '0';
    signal s_err    : integer range 0 to 7 := 0;

    function digit_to_ascii(d : integer) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned(d + 48, 8));
    end function;
begin
    process(clk)
        variable cur_byte : std_logic_vector(7 downto 0);
        variable body_idx : integer;
    begin
        if rising_edge(clk) then
            tx_send <= '0';

            case state is
                when IDLE =>
                    if trigger = '1' then
                        s_pin <= pin_in;
                        s_dig <= digits_in;
                        s_ok  <= ok_in;
                        s_err <= err_in;
                        idx   <= 0;
                        -- calcul de la longueur totale a emettre
                        if ok_in = '1' then
                            max_idx <= digits_in + 4;   -- pin + ":OK\r\n" = dig+5, indices 0..(dig+4)
                        else
                            max_idx <= digits_in + 7;   -- pin + ":NOK-E\r\n" = dig+8, indices 0..(dig+7)
                        end if;
                        state <= SEND_BYTE;
                    end if;

                when SEND_BYTE =>
                    -- Determine le caractere a emettre selon idx et s_dig
                    if s_dig = 2 then
                        case idx is
                            when 0 => cur_byte := digit_to_ascii((s_pin / 10) mod 10);
                            when 1 => cur_byte := digit_to_ascii(s_pin mod 10);
                            when 2 => cur_byte := x"3A";  -- ':'
                            when others =>
                                body_idx := idx - 3;
                                if s_ok = '1' then
                                    -- "OK\r\n" : O,K,CR,LF
                                    case body_idx is
                                        when 0 => cur_byte := x"4F";  -- 'O'
                                        when 1 => cur_byte := x"4B";  -- 'K'
                                        when 2 => cur_byte := x"0D";  -- CR
                                        when others => cur_byte := x"0A";  -- LF
                                    end case;
                                else
                                    -- "NOK-E\r\n" : N,O,K,-,E,CR,LF
                                    case body_idx is
                                        when 0 => cur_byte := x"4E";  -- 'N'
                                        when 1 => cur_byte := x"4F";  -- 'O'
                                        when 2 => cur_byte := x"4B";  -- 'K'
                                        when 3 => cur_byte := x"2D";  -- '-'
                                        when 4 => cur_byte := digit_to_ascii(s_err);
                                        when 5 => cur_byte := x"0D";  -- CR
                                        when others => cur_byte := x"0A";  -- LF
                                    end case;
                                end if;
                        end case;
                    else  -- s_dig = 3
                        case idx is
                            when 0 => cur_byte := digit_to_ascii((s_pin / 100) mod 10);
                            when 1 => cur_byte := digit_to_ascii((s_pin / 10) mod 10);
                            when 2 => cur_byte := digit_to_ascii(s_pin mod 10);
                            when 3 => cur_byte := x"3A";  -- ':'
                            when others =>
                                body_idx := idx - 4;
                                if s_ok = '1' then
                                    case body_idx is
                                        when 0 => cur_byte := x"4F";
                                        when 1 => cur_byte := x"4B";
                                        when 2 => cur_byte := x"0D";
                                        when others => cur_byte := x"0A";
                                    end case;
                                else
                                    case body_idx is
                                        when 0 => cur_byte := x"4E";
                                        when 1 => cur_byte := x"4F";
                                        when 2 => cur_byte := x"4B";
                                        when 3 => cur_byte := x"2D";
                                        when 4 => cur_byte := digit_to_ascii(s_err);
                                        when 5 => cur_byte := x"0D";
                                        when others => cur_byte := x"0A";
                                    end case;
                                end if;
                        end case;
                    end if;

                    tx_data <= cur_byte;
                    tx_send <= '1';
                    state   <= WAIT_START;

                when WAIT_START =>
                    if tx_busy = '1' then
                        state <= WAIT_END;
                    end if;

                when WAIT_END =>
                    if tx_busy = '0' then
                        state <= NEXT_IDX;
                    end if;

                when NEXT_IDX =>
                    if idx = max_idx then
                        state <= IDLE;
                    else
                        idx   <= idx + 1;
                        state <= SEND_BYTE;
                    end if;
            end case;
        end if;
    end process;
end architecture;