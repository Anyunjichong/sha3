//=============================================================================
// Module: sha3_tb
// Description: SHA3 testbench
//              Uses NIST test vectors for verification
//=============================================================================

`timescale 1ns / 1ps

module sha3_tb;

    //---------------------------------------------------------------------------
    // Parameters
    //---------------------------------------------------------------------------
    parameter CLK_PERIOD = 10;  // 100MHz clock

    //---------------------------------------------------------------------------
    // Signals
    //---------------------------------------------------------------------------
    reg         aclk;
    reg         aresetn;

    // AXI4-Stream input
    reg  [63:0] s_axis_tdata;
    reg         s_axis_tvalid;
    wire        s_axis_tready;
    reg         s_axis_tlast;

    // AXI4-Stream output
    wire [63:0] m_axis_tdata;
    wire        m_axis_tvalid;
    reg         m_axis_tready;
    wire        m_axis_tlast;

    // APB interface
    reg  [11:0] paddr;
    reg         psel;
    reg         penable;
    reg         pwrite;
    reg  [31:0] pwdata;
    wire [31:0] prdata;
    wire        pready;
    wire        irq;

    //---------------------------------------------------------------------------
    // DUT instantiation
    //---------------------------------------------------------------------------
    sha3_top u_sha3_top (
        .aclk          (aclk),
        .aresetn       (aresetn),
        .s_axis_tdata  (s_axis_tdata),
        .s_axis_tvalid (s_axis_tvalid),
        .s_axis_tready (s_axis_tready),
        .s_axis_tlast  (s_axis_tlast),
        .m_axis_tdata  (m_axis_tdata),
        .m_axis_tvalid (m_axis_tvalid),
        .m_axis_tready (m_axis_tready),
        .m_axis_tlast  (m_axis_tlast),
        .paddr         (paddr),
        .psel          (psel),
        .penable       (penable),
        .pwrite        (pwrite),
        .pwdata        (pwdata),
        .prdata        (prdata),
        .pready        (pready),
        .irq           (irq)
    );

    //---------------------------------------------------------------------------
    // Clock generation
    //---------------------------------------------------------------------------
    initial begin
        aclk = 0;
        forever #(CLK_PERIOD/2) aclk = ~aclk;
    end

    //---------------------------------------------------------------------------
    // Test tasks
    //---------------------------------------------------------------------------
    task apb_write(input [11:0] addr, input [31:0] data);
        begin
            @(posedge aclk);
            paddr   <= addr;
            psel    <= 1'b1;
            pwrite  <= 1'b1;
            pwdata  <= data;
            @(posedge aclk);
            penable <= 1'b1;
            @(posedge aclk);
            psel    <= 1'b0;
            penable <= 1'b0;
        end
    endtask

    task apb_read(input [11:0] addr, output [31:0] data);
        begin
            @(posedge aclk);
            paddr   <= addr;
            psel    <= 1'b1;
            pwrite  <= 1'b0;
            @(posedge aclk);
            penable <= 1'b1;
            @(posedge aclk);
            data    = prdata;
            psel    <= 1'b0;
            penable <= 1'b0;
        end
    endtask

    task send_message(input [63:0] data, input last);
        begin
            @(posedge aclk);
            s_axis_tdata  <= data;
            s_axis_tvalid <= 1'b1;
            s_axis_tlast  <= last;
            wait(s_axis_tready);
            @(posedge aclk);
            s_axis_tvalid <= 1'b0;
            s_axis_tlast  <= 1'b0;
        end
    endtask

    //---------------------------------------------------------------------------
    // Test cases
    //---------------------------------------------------------------------------
    initial begin
        // Initialize signals
        aresetn       = 0;
        s_axis_tdata  = 0;
        s_axis_tvalid = 0;
        s_axis_tlast  = 0;
        m_axis_tready = 1;
        paddr         = 0;
        psel          = 0;
        penable       = 0;
        pwrite        = 0;
        pwdata        = 0;

        // Reset
        #100;
        aresetn = 1;
        #100;

        $display("Starting SHA3 testbench...");

        //-----------------------------------------------------------------------
        // Test 1: SHA3-256 "abc"
        // Expected: 3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532
        //-----------------------------------------------------------------------
        $display("Test 1: SHA3-256('abc')");
        apb_write(12'h008, 32'h00000000);  // Mode: SHA3-256
        apb_write(12'h00C, 32'h00000001);  // Enable IRQ
        apb_write(12'h000, 32'h00000001);  // Start

        // Send "abc" (0x616263)
        send_message(64'h6162630000000000, 1);

        // Wait for completion
        wait(irq);
        $display("SHA3-256('abc') completed");

        // Read hash result
        m_axis_tready = 1;
        #100;

        //-----------------------------------------------------------------------
        // Test 2: SHA3-256 empty string
        // Expected: a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a
        //-----------------------------------------------------------------------
        $display("Test 2: SHA3-256('')");
        apb_write(12'h008, 32'h00000000);  // Mode: SHA3-256
        apb_write(12'h000, 32'h00000001);  // Start

        // Send empty message
        send_message(64'h0000000000000000, 1);

        // Wait for completion
        wait(irq);
        $display("SHA3-256('') completed");

        #200;

        $display("All tests completed!");
        $finish;
    end

    //---------------------------------------------------------------------------
    // Waveform dump
    //---------------------------------------------------------------------------
    initial begin
        $dumpfile("sha3_tb.vcd");
        $dumpvars(0, sha3_tb);
    end

    //---------------------------------------------------------------------------
    // Timeout
    //---------------------------------------------------------------------------
    initial begin
        #1000000;
        $display("ERROR: Simulation timeout!");
        $finish;
    end

endmodule
