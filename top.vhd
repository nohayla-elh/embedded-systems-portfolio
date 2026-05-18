library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.response_pkg.all;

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
        port (
            STDBY    : in  std_logic;
            OSC      : out std_logic;
            SEDSTDBY : out std_logic
        );
    end component;

    signal clk : std_logic;

    signal rx_data  : std_logic_vector(7 downto 0);
    signal rx_valid : std_logic;

    signal pin_num   : integer range 0 to 102;
    signal pin_val   : std_logic;
    signal cmd_valid : std_logic;

    signal resp_trig    : std_logic;
    signal resp_count   : integer range 0 to 16;
    signal resp_results : array_of_results;
    signal resp_busy    : std_logic;

    signal tx_send : std_logic := '0';
    signal tx_data : std_logic_vector(7 downto 0);
    signal tx_busy : std_logic;
	
	signal resp_global_err : integer range 0 to 7;

    attribute syn_keep       : boolean;
    attribute syn_noprune    : boolean;
    attribute syn_preserve   : boolean;
    attribute syn_force_pads : boolean;
    attribute syn_keep       of UART_TX : signal is true;
    attribute syn_noprune    of UART_TX : signal is true;
    attribute syn_preserve   of UART_TX : signal is true;
    attribute syn_force_pads of UART_TX : signal is true;

begin

    osc_inst : OSCH
        generic map ("26.60")
        port map (
            STDBY    => '0',
            OSC      => clk,
            SEDSTDBY => open
        );

    uart_rx_inst : entity work.uart_rx
        port map (clk, UART_RX, rx_data, rx_valid);

    parser_inst : entity work.cmd_parser
        port map (
            clk          => clk,
            data_in      => rx_data,
            data_valid   => rx_valid,
            pin_out      => pin_num,
            val_out      => pin_val,
            cmd_valid    => cmd_valid,
            resp_trig    => resp_trig,
            resp_count   => resp_count,
            resp_results => resp_results,
            resp_busy    => resp_busy,
			resp_global_err => resp_global_err
			
        );

    gpio_inst : entity work.gpio_controller
        port map (clk, pin_num, pin_val, cmd_valid, pins);

    resp_gen_inst : entity work.response_generator
        port map (
            clk        => clk,
            trigger    => resp_trig,
            results_in => resp_results,
            count_in   => resp_count,
            tx_busy    => tx_busy,
            tx_data    => tx_data,
            tx_send    => tx_send,
            busy       => resp_busy,
			global_err_in => resp_global_err
        );

    uart_tx_inst : entity work.uart_tx
        port map (
            clk     => clk,
            data_in => tx_data,
            send    => tx_send,
            tx      => UART_TX,
            busy    => tx_busy
        );

end architecture rtl;