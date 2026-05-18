library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
entity uart_rx is
    port (
        clk         : in  std_logic;
        rx          : in  std_logic;
        data_out    : out std_logic_vector(7 downto 0);
        data_valid  : out std_logic
    );
end entity;
architecture rtl of uart_rx is
    constant BIT_PERIOD  : integer := 231;
    constant HALF_PERIOD : integer := 115;
    signal rx_sync : std_logic_vector(2 downto 0) := "111";
    signal rx_s    : std_logic;
    type state_t is (IDLE, START, DATA, STOP);
    signal state   : state_t := IDLE;
    signal tick    : integer range 0 to BIT_PERIOD-1 := 0;
    signal bidx    : integer range 0 to 7 := 0;
    signal shift   : std_logic_vector(7 downto 0) := (others => '0');
begin
    -- Synchroniseur
    process(clk) begin
        if rising_edge(clk) then
            rx_sync <= rx_sync(1 downto 0) & rx;
        end if;
    end process;
    rx_s <= rx_sync(2);
    process(clk)
    begin
        if rising_edge(clk) then
            data_valid <= '0';
            case state is
                when IDLE =>
                    if rx_s = '0' then 
                        state <= START; 
                        tick <= 0; 
                    end if;
                when START =>
                    if tick = HALF_PERIOD then
                        if rx_s = '0' then
                            state <= DATA;
                            bidx <= 0;
                            tick <= 0;
                        else
                            state <= IDLE;
                        end if;
                    else
                        tick <= tick + 1;
                    end if;
                when DATA =>
                    if tick = BIT_PERIOD-1 then
                        shift <= rx_s & shift(7 downto 1);
                        tick <= 0;
                        if bidx = 7 then
                            state <= STOP;
                        else
                            bidx <= bidx + 1;
                        end if;
                    else
                        tick <= tick + 1;
                    end if;
                when STOP =>
                    if tick = BIT_PERIOD-1 then
                        data_out   <= shift;
                        data_valid <= '1';
                        state      <= IDLE;
                    else
                        tick <= tick + 1;
                    end if;
            end case;
        end if;
    end process;
end architecture;