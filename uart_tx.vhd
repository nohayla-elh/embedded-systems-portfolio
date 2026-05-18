library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity uart_tx is
    port (
        clk      : in  std_logic;
        data_in  : in  std_logic_vector(7 downto 0);
        send     : in  std_logic;        -- impulsion 1 cycle
        tx       : out std_logic;
        busy     : out std_logic
    );
end entity;

architecture rtl of uart_tx is
    constant BIT_PERIOD : integer := 231;
    
    type state_t is (IDLE, START_BIT, DATA_BITS, STOP_BIT);
    signal state : state_t := IDLE;
    signal tick  : integer range 0 to BIT_PERIOD-1 := 0;
    signal bidx  : integer range 0 to 7 := 0;
    signal shift : std_logic_vector(7 downto 0);
    signal tx_reg : std_logic := '1';
begin
    tx <= tx_reg;
    busy <= '0' when state = IDLE else '1';

    process(clk)
    begin
        if rising_edge(clk) then
            case state is
                when IDLE =>
                    tx_reg <= '1';
                    if send = '1' then
					
                        shift <= data_in;
                        state <= START_BIT;
                        tick  <= 0;
                    end if;

                when START_BIT =>
                    tx_reg <= '0';
                    if tick = BIT_PERIOD-1 then
                        tick <= 0;
                        bidx <= 0;
                        state <= DATA_BITS;
                    else
                        tick <= tick + 1;
                    end if;

                when DATA_BITS =>
                    tx_reg <= shift(bidx);
                    if tick = BIT_PERIOD-1 then
                        tick <= 0;
                        if bidx = 7 then
                            state <= STOP_BIT;
                        else
                            bidx <= bidx + 1;
                        end if;
                    else
                        tick <= tick + 1;
                    end if;

                when STOP_BIT =>
                    tx_reg <= '1';
                    if tick = BIT_PERIOD-1 then
                        state <= IDLE;
                    else
                        tick <= tick + 1;
                    end if;
            end case;
        end if;
    end process;
end architecture;