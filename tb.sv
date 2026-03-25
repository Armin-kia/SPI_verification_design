class trnsaction;
  randc logic newd;
  randc logic [11:0] din;
  logic [11:0] din_tmp ;
  logic cs;
  logic mosi;
  
  constraint newd_cons {newd == 1;}
  
  task display(string source);
    $display(" [%0t]newd: %0d | din: %0b | at time: %0t",source, newd, din ,$time());
  endtask
  
  function trnsaction copy();
    copy = new();
    copy.newd = newd;
    copy.din = din;
  endfunction
  
endclass
    
   //////generator ___________________________________
    
    class generator;
      trnsaction trns;
      mailbox #(trnsaction) mbx;
      int i;
      event done, drvnext, sbrdnext;
      
      //
      function new(mailbox #(trnsaction) mbx);
        this.mbx = mbx;
        trns = new();
      endfunction
      //
      task run(input int count);
        i = 0;
        repeat(count) begin
          i++;
          $display("[Gen] data no: %0d", i);
          assert(trns.randomize) else $display("Randomization Failed");
          mbx.put(trns.copy);
          trns.display("Gen");
          @(drvnext);
          @(sbrdnext);
          
        end
        -> done;
      endtask
      
    endclass
    
    ////driver _______________________________________
    
    class driver ;
      virtual spi_if inf;
      trnsaction trns;
      mailbox #(trnsaction) mbx;
      event drvnext;
      ///
      function new(mailbox #(trnsaction) mbx);
        this.mbx = mbx;
      endfunction
      ///
      task run();
        trns = new();
        forever begin
          @(posedge inf.clk);
           mbx.get(trns);
          if(trns.newd == 1) begin
            $display("drivers received");
         // trns.display();
          inf.din  <= trns.din;
          inf.newd <= trns.newd;
            repeat(24)@(posedge inf.clk);
		  inf.newd <= 0;
            -> drvnext;
          end
        end
      endtask  
      
    endclass
        
     ///monitor _______________________________________
        
      class monitor;
        trnsaction trns;        
        virtual spi_if inf;
        mailbox #(trnsaction) mbx;
        int i;
        event packet;
        //
        function new(mailbox #(trnsaction) mbx);
        this.mbx = mbx;
      endfunction
      //
      task run();
      
          
      forever begin
        @(posedge inf.sclk);
          while(inf.cs == 0) begin		
                    trns = new();
          i=0;
          trns.newd = inf.newd;
          trns.din = inf.din;
            $display("Monitor received");
            trns.display("Monitor"); 
            repeat(12) begin			
              @(posedge inf.sclk);
              $display("i = %0d mosi : %0d",i, inf.mosi);       
              trns.din_tmp[i] = inf.mosi;
              i++;
            end // repeat end
            mbx.put(trns);
            -> packet;
            $display("[Mon] temp: %0b", trns.din_tmp);
            repeat(1) @(posedge inf.clk);
          end // while end 
      end // forever
       endtask
        
      endclass
        
        ////scoreboard ______________________________
        
        class scoreboard;
        trnsaction trns;        
        mailbox #(trnsaction) mbx;
         monitor mon;
		event packet, sbrdnext;
                    
          function new(mailbox #(trnsaction) mbx);
        this.mbx = mbx;
       endfunction
          
        task run();
          trns = new();
		  forever begin
            @(packet);
            mbx.get(trns);
            $display("received number is %0d",trns.din_tmp );
          if (trns.din_tmp == trns.din) $display("data has been correctly sent");
          else  $display("trnasmition failed");
         -> sbrdnext;
          end
        endtask
          
        endclass
          
          /////
          
          class environment;
            generator gen;
            driver drv;
            monitor mon;
            scoreboard sbrd;
            virtual spi_if inf;
            event done;
            /////
            function new(  virtual spi_if inf);
            mailbox #(trnsaction) mbxgd;
            mailbox #(trnsaction) mbxms;
              mbxgd = new();
              mbxms = new();
            gen = new(mbxgd);
            drv = new(mbxgd);
            mon = new(mbxms);
            sbrd = new(mbxms);
              drv.inf = this.inf;
              mon.inf = this.inf;
              sbrd.packet = mon.packet;
              gen.drvnext = drv.drvnext;
              sbrd.sbrdnext = gen.sbrdnext;
			  done = gen.done ;
              this.inf = inf;
             drv.inf = this.inf;
              mon.inf = this.inf;
                           
            endfunction;
            //-----------
            task pre_test();
              inf.rst = 1;
              repeat(5)@(posedge inf.clk)
              $display("((RESET INSERTED))");
              inf.rst = 0;
            endtask
            //----------
            task test();              
              fork 
                gen.run(10);
                drv.run();
                mon.run();
                sbrd.run();
              join_any
            endtask
            //-----------
          endclass
          
          
 module tb;
   environment env;
   spi_if inf();
   spi_master dut (.clk(inf.clk), .newd(inf.newd), .rst(inf.rst), .din(inf.din), .sclk(inf.sclk), .cs(inf.cs), .mosi(inf.mosi));
   
   initial begin
     inf.clk = 0;
   end
   
   always #10 inf.clk <= ~inf.clk;
     
   initial begin
     env= new(inf);
   
     env.pre_test();
     env.test();
   end
   
   initial begin
     $dumpfile("dump.vcd");
     $dumpvars;
   end
   
   initial begin
     wait(env.done.triggered);// #6000;
     $finish();
   end
   
 endmodule
