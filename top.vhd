library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity top is
    port (
        UART_RX : in  std_logic;
        UART_TX : out std_logic;
        pins    : out std_logic_vector(102 downto 0)
    );
end entity top;

architecture rtl of top is

    component OSCH
        generic (NOM_FREQ : string := "26.60");
        port (STDBY : in std_logic; OSC : out std_logic; SEDSTDBY : out std_logic);
    end component;

    signal clk       : std_logic;
    signal pins_reg  : std_logic_vector(102 downto 0) := (others => '0');

    attribute syn_keep     : boolean;
    attribute syn_noprune  : boolean;
    attribute syn_preserve : boolean;

    attribute syn_keep    of pins_reg : signal is true;
    attribute syn_noprune of pins_reg : signal is true;
    attribute syn_preserve of pins_reg: signal is true;

    constant BIT_PERIOD  : integer := 231;
    constant HALF_PERIOD : integer := 115;
    constant NB_PINS     : integer := 103;
    constant MAX_TOKENS  : integer := 16;        -- réduit

    -- Synchroniseur
    signal rx_sync : std_logic_vector(2 downto 0) := "111";
    signal rx_s    : std_logic;

    -- UART RX
    type rx_state_t is (RX_IDLE, RX_START, RX_DATA, RX_STOP);
    signal rx_state : rx_state_t := RX_IDLE;
    signal rx_tick  : integer range 0 to BIT_PERIOD-1 := 0;
    signal rx_bidx  : integer range 0 to 7 := 0;
    signal rx_shift : std_logic_vector(7 downto 0) := (others => '0');
    signal rx_byte  : std_logic_vector(7 downto 0) := (others => '0');
    signal rx_valid : std_logic := '0';

    -- Parseur simplifié
    signal ps_state : integer range 0 to 7 := 0;   -- 0=wait, 1=digit1, etc.
    signal pend_idx : integer range 0 to 255 := 0;
    signal pend_val : std_logic := '0';
    signal cmd_ready : std_logic := '0';

    -- TX simplifié
    signal tx_state : integer range 0 to 15 := 0;
    signal tx_tick  : integer range 0 to BIT_PERIOD-1 := 0;
    signal tx_bidx  : integer range 0 to 7 := 0;
    signal tx_shift : std_logic_vector(7 downto 0) := (others => '0');
    signal tx_line  : std_logic := '1';
    signal tx_busy  : std_logic := '0';

begin

    osc_inst : OSCH generic map ("26.60") port map ('0', clk, open);

    pins    <= pins_reg;
    UART_TX <= tx_line;

    -- Synchroniseur RX
    process(clk) begin
        if rising_edge(clk) then
            rx_sync <= rx_sync(1 downto 0) & UART_RX;
        end if;
    end process;
    rx_s <= rx_sync(2);

    -- ====================== RX UART ======================
    process(clk)
    begin
        if rising_edge(clk) then
            rx_valid <= '0';
            case rx_state is
                when RX_IDLE =>
                    if rx_s = '0' then rx_state <= RX_START; rx_tick <= 0; end if;
                when RX_START =>
                    if rx_tick = HALF_PERIOD then
                        if rx_s = '0' then rx_state <= RX_DATA; rx_bidx <= 0; rx_tick <= 0;
                        else rx_state <= RX_IDLE; end if;
                    else rx_tick <= rx_tick + 1; end if;
                when RX_DATA =>
                    if rx_tick = BIT_PERIOD-1 then
                        rx_shift <= rx_s & rx_shift(7 downto 1);
                        rx_tick <= 0;
                        if rx_bidx = 7 then rx_state <= RX_STOP;
                        else rx_bidx <= rx_bidx + 1; end if;
                    else rx_tick <= rx_tick + 1; end if;
                when RX_STOP =>
                    if rx_tick = BIT_PERIOD-1 then
                        rx_byte  <= rx_shift;
                        rx_valid <= '1';
                        rx_state <= RX_IDLE;
                    else rx_tick <= rx_tick + 1; end if;
            end case;
        end if;
    end process;

    -- ====================== Parseur + Application (simplifié) ======================
    process(clk)
        variable d : integer range 0 to 9;
    begin
        if rising_edge(clk) then
            cmd_ready <= '0';

            if rx_valid = '1' then
                -- À implémenter plus proprement (version légère)
                -- Pour l'instant on garde une version basique
                if rx_byte = x"28" then          -- '('
                    pend_idx <= 0;
                    ps_state <= 1;
                elsif ps_state = 1 then          -- digit1
                    if rx_byte >= x"30" and rx_byte <= x"39" then
                        pend_idx <= (to_integer(unsigned(rx_byte))-48)*10;
                        ps_state <= 2;
                    end if;
                elsif ps_state = 2 then          -- digit2
                    if rx_byte >= x"30" and rx_byte <= x"39" then
                        pend_idx <= pend_idx + (to_integer(unsigned(rx_byte))-48);
                        ps_state <= 3;
                    end if;
                elsif ps_state = 3 then          -- ':'
                    if rx_byte = x"3A" then ps_state <= 4; end if;
                elsif ps_state = 4 then          -- 0 or 1
                    if rx_byte = x"30" then pend_val <= '0'; ps_state <= 5;
                    elsif rx_byte = x"31" then pend_val <= '1'; ps_state <= 5; end if;
                elsif ps_state = 5 then          -- ',' or ')'
                    if pend_idx < NB_PINS then
                        pins_reg(pend_idx) <= pend_val;
                    end if;
                    if rx_byte = x"29" then      -- ')'
                        cmd_ready <= '1';
                        ps_state <= 0;
                    else
                        ps_state <= 1;           -- nouvelle pin
                    end if;
                end if;
            end if;
        end if;
    end process;

    -- ====================== TX simplifié (très important) ======================
    process(clk)
    begin
        if rising_edge(clk) then
            case tx_state is
                when 0 =>                       -- IDLE
                    tx_line <= '1';
                    tx_busy <= '0';
                    if cmd_ready = '1' then
                        tx_busy <= '1';
                        tx_state <= 1;          -- envoi '('
                    end if;

                when 1 => tx_shift <= x"28"; tx_state <= 10;   -- '('
                when 2 => tx_shift <= x"59"; tx_state <= 10;   -- 'Y'
				when 3 => tx_shift <= x"59"; tx_state <= 10;   -- 'Y'
                when 4 => tx_shift <= x"45"; tx_state <= 10;   -- 'E'
                when 5 => tx_shift <= x"53"; tx_state <= 5;    -- 'S' puis ')'
                when 6 => tx_shift <= x"29"; tx_state <= 6;    -- ')'
                when 7 => tx_shift <= x"0D"; tx_state <= 7;    -- CR
                when 8 => tx_shift <= x"0A"; tx_state <= 0;    -- LF + retour idle

                when 10 =>  -- TX_LOAD + START + DATA + STOP
                    -- (je peux te faire une version plus complète si besoin)
                    tx_state <= tx_state + 1;   -- placeholder pour l'instant
                when others => tx_state <= 0;
            end case;
        end if;
    end process;

end architecture rtl;