using System;
using System.IO;
using System.IO.Pipes;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.ComponentModel;
using System.Collections.Generic;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;

// Query-only Windows calls, confined to the child owned by this runner.
public sealed class Phase8EditorMemoryObserver : IDisposable {
    [StructLayout(LayoutKind.Sequential)] struct FT { public uint low, high; public long Value { get { return ((long)high<<32)|low; } } }
    [DllImport("kernel32.dll",SetLastError=true)] static extern bool GetProcessTimes(IntPtr h,out FT c,out FT e,out FT k,out FT u);
    [DllImport("kernel32.dll",SetLastError=true)] static extern bool GetThreadTimes(IntPtr h,out FT c,out FT e,out FT k,out FT u);
    [DllImport("kernel32.dll",SetLastError=true)] static extern IntPtr OpenThread(uint access,bool inherit,uint id);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll",SetLastError=true)] static extern bool GetNamedPipeClientProcessId(IntPtr pipe,out uint pid);
    [DllImport("user32.dll",SetLastError=true)] static extern uint GetWindowThreadProcessId(IntPtr window,out uint pid);
    struct Counts { public long tu,tk,pu,pk,qpc; }
    sealed class Span { public long id,parent; public string kind,stage; public int sample; }
    readonly NamedPipeServerStream pipe;
    readonly string directory,run,fixture,role,binary,source,preparation,anchorLayout,refreshReuse,firstRefresh,action;
    static readonly string[] WorkNames={"anchor_map","anchor_cursor","anchor_runs","map_check","map_endpoint","map_reservation","map_composition","reservation_source","overlay_lookup","refresh_build","reservation_rebuild","reservation_reuse","composition_reuse","refresh_unchanged"};
    readonly string[] workNames;
    readonly int samples,warmups,protocol;
    readonly StreamWriter trace,frames,contexts,details,memory;
    readonly Stack<Span> stack=new Stack<Span>();
    IntPtr thread=IntPtr.Zero;
    uint threadId;
    long processCreation,threadCreation,seq,peak;
    Span lastRoot;
    bool framePending,resetPending;
    string beforeKey="",contextKey="";
    int frameCount,rootCount,resetCount;
    int workIndex;
    bool mappingSent;
    public Phase8EditorMemoryObserver(string name,string directory,string run,string fixture,string role,int samples,int warmups,string binary,string source,string preparation,string anchorLayout,string refreshReuse,string firstRefresh,string action,int protocol) {
        this.directory=directory;this.run=run;this.fixture=fixture;this.role=role;this.samples=samples;this.warmups=warmups;this.binary=binary;this.source=source;
        this.preparation=preparation;
        this.anchorLayout=anchorLayout;
        this.refreshReuse=refreshReuse;
        this.firstRefresh=firstRefresh;this.action=action;this.protocol=protocol;
        Check(protocol==6,"observer protocol differs");
        Check(preparation=="indexed"&&anchorLayout=="optimized"&&(refreshReuse=="baseline"||refreshReuse=="optimized"),"refresh-reuse policy differs");
        if(protocol==6)Check(refreshReuse=="optimized"&&firstRefresh=="optimized"&&(action=="edit"||action=="selection"),"first-refresh policy/action differs");
        else Check(firstRefresh=="baseline"&&action=="edit","protocol5 contains protocol6 arguments");
        workNames=WorkNames;
        if(protocol==6){var extra=new[]{"source_prepare","source_reuse","source_release","source_snapshot","source_check","refresh_projection"};workNames=new string[WorkNames.Length+extra.Length];Array.Copy(WorkNames,workNames,WorkNames.Length);Array.Copy(extra,0,workNames,WorkNames.Length,extra.Length);}
        pipe=new NamedPipeServerStream(name,PipeDirection.InOut,1,PipeTransmissionMode.Byte,PipeOptions.Asynchronous|PipeOptions.CurrentUserOnly);
        trace=new StreamWriter(Path.Combine(directory,"native.csv"),false,new UTF8Encoding(false)){AutoFlush=true};
        frames=new StreamWriter(Path.Combine(directory,"frames.csv"),false,new UTF8Encoding(false)){AutoFlush=true};
        contexts=new StreamWriter(Path.Combine(directory,"contexts.csv"),false,new UTF8Encoding(false)){AutoFlush=true};
        details=new StreamWriter(Path.Combine(directory,"preparation.csv"),false,new UTF8Encoding(false)){AutoFlush=true};
        memory=new StreamWriter(Path.Combine(directory,"memory.csv"),false,new UTF8Encoding(false)){AutoFlush=true};
        memory.WriteLine("memory_schema,run_id,pid,process_creation_100ns,seq,point,kind,sample,stage,qpc_begin,qpc_end,working_set_bytes,private_bytes,peak_working_set_bytes");
        details.WriteLine("record,run_id,kind,sample,point,stage,calls,units,wall_ns,digest,reference_digest");
        trace.WriteLine("record,run_id,seq,parent,kind,sample,stage,wall_ns,thread_user_100ns,thread_kernel_100ns,process_user_100ns,process_kernel_100ns,observer_tick,thread_id");
        frames.WriteLine("run_id,record,kind,sample,source_bytes,source_digest,display_digest,revision,presents,projection_current,reference_digest,after_end_ack");
        contexts.WriteLine("run_id,kind,sample,point,caret,anchor,selections,width,height,scale_bits,scroll_line,scroll_vertical_bits,scroll_horizontal_bits,reservations_digest");
    }
    static void Check(bool value,string message){if(!value)throw new Exception("Native "+message);}
    static long Number(string s){long n;Check(s.Length>0&&Array.TrueForAll(s.ToCharArray(),c=>c>='0'&&c<='9')&&long.TryParse(s,out n),"invalid integer");return long.Parse(s,System.Globalization.CultureInfo.InvariantCulture);}
    Counts Read(Process process) {
        FT pc,pe,pk,pu,tc,te,tk,tu;
        if(!GetProcessTimes(process.Handle,out pc,out pe,out pk,out pu)||!GetThreadTimes(thread,out tc,out te,out tk,out tu))throw new Win32Exception(Marshal.GetLastWin32Error());
        Check(pc.Value==processCreation&&tc.Value==threadCreation,"creation identity changed");
        return new Counts{tu=tu.Value,tk=tk.Value,pu=pu.Value,pk=pk.Value,qpc=Stopwatch.GetTimestamp()};
    }
    public sealed class MemoryPoint {
        public int pid;
        public long creation,qpc_begin,qpc_end,working_set_bytes,private_bytes,peak_working_set_bytes;
    }
    public static MemoryPoint QueryMemory(Process process,long expectedCreation) {
        var point=new MemoryPoint{pid=process.Id,qpc_begin=Stopwatch.GetTimestamp()};
        FT created=default(FT),exited,kernel,user;
        Check(expectedCreation>0&&!process.HasExited&&GetProcessTimes(process.Handle,out created,out exited,out kernel,out user)&&created.Value==expectedCreation,"memory creation identity differs");
        process.Refresh();
        point.working_set_bytes=process.WorkingSet64;point.private_bytes=process.PrivateMemorySize64;point.peak_working_set_bytes=process.PeakWorkingSet64;
        Check(!process.HasExited&&GetProcessTimes(process.Handle,out created,out exited,out kernel,out user)&&created.Value==expectedCreation,"memory target exited/changed");
        point.creation=created.Value;point.qpc_end=Stopwatch.GetTimestamp();
        Check(point.working_set_bytes>0&&point.private_bytes>0&&point.peak_working_set_bytes>=point.working_set_bytes,"memory values differ");
        return point;
    }
    void Memory(Process process,string kind,Span span) {
        var point=QueryMemory(process,processCreation);peak=Math.Max(peak,point.peak_working_set_bytes);
        if(peak>1500000000)throw new OutOfMemoryException("Native working-set guard");
        memory.WriteLine(string.Join(",",1,run,point.pid,point.creation,span.id,kind,span.kind,span.sample,span.stage,point.qpc_begin,point.qpc_end,point.working_set_bytes,point.private_bytes,point.peak_working_set_bytes));
    }
    void Row(Process process,string kind,Span span,long wall,Counts c){
        trace.WriteLine(string.Join(",",kind,run,span.id,span.parent,span.kind,span.sample,span.stage,wall,c.tu,c.tk,c.pu,c.pk,c.qpc,threadId));
        // CPU snapshot precedes query bookends. The target waits for this ACK.
        if(span.parent==0)Memory(process,kind,span);
    }
    static void Save(string path,object value){File.WriteAllText(path,JsonSerializer.Serialize(value,new JsonSerializerOptions{WriteIndented=true})+"\n",new UTF8Encoding(false));}
    public sealed class ForcedExitOutcome {
        public bool exit_available;
        public int exit_code=-1;
        public string cleanup_error="",error="";
    }
    public static ForcedExitOutcome CompleteForcedExit(Action kill,Func<int,bool> boundedWait,Func<int> readExitCode,string originalError) {
        var result=new ForcedExitOutcome{error=originalError};
        try {
            kill();
            if(!boundedWait(5000))throw new TimeoutException("Native forced shutdown deadline (5 seconds)");
            result.exit_code=readExitCode();result.exit_available=true;
        }catch(Exception e){
            result.cleanup_error=e.Message;
            result.error=(originalError.Length>0?originalError+"; ":"")+e.Message;
        }
        return result;
    }
    void Guard(Process process,Stopwatch watch) {
        if(watch.Elapsed.TotalSeconds>=90)throw new TimeoutException("Native deadline");
        process.Refresh();
        if(!process.HasExited){peak=Math.Max(peak,process.PeakWorkingSet64);if(peak>1500000000)throw new OutOfMemoryException("Native working-set guard");}
    }
    void Await(Task task,Process process,Stopwatch watch) {
        while(!task.Wait(20)){Guard(process,watch);if(process.HasExited)throw new Exception("Native child exited before protocol completion");}
        task.GetAwaiter().GetResult();Guard(process,watch);
    }
    public bool Run(Process process) {
        var watch=Stopwatch.StartNew();string status="failed",error="",cleanupError="";bool done=false,exitAvailable=false;int exit=-1;
        try {
            Await(pipe.WaitForConnectionAsync(),process,watch);
            var reader=new StreamReader(pipe,Encoding.UTF8,false,4096,true);
            var writer=new StreamWriter(pipe,new UTF8Encoding(false),4096,true){AutoFlush=true};
            var pending=reader.ReadLineAsync();Await(pending,process,watch);string hello=pending.Result;
            Check(hello!=null&&hello.Length<1024,"missing handshake");string[] h=hello.Split(',');
            Check(h.Length==(protocol==6?16:14)&&h[0]=="hello"&&h[1]==protocol.ToString(System.Globalization.CultureInfo.InvariantCulture)&&h[2]==run&&Number(h[3])==process.Id&&h[5]==fixture&&h[6]==role&&Number(h[7])==samples&&Number(h[8])==warmups&&h[11]==preparation&&h[12]==anchorLayout&&h[13]==refreshReuse,"handshake differs");
            if(protocol==6)Check(h[14]==firstRefresh&&h[15]==action,"observed first-refresh policy/action differs");
            var identity=Phase8EditorMemoryFixture.Get(fixture);Check(Number(h[9])==identity.source_bytes&&h[10]==identity.source_digest,"fixture identity differs");
            uint client;Check(GetNamedPipeClientProcessId(pipe.SafePipeHandle.DangerousGetHandle(),out client)&&client==(uint)process.Id,"pipe client PID differs");
            uint windowPid;threadId=GetWindowThreadProcessId(new IntPtr(Number(h[4])),out windowPid);Check(threadId!=0&&windowPid==(uint)process.Id,"window ownership differs");
            thread=OpenThread(0x0800,false,threadId);Check(thread!=IntPtr.Zero,"UI thread cannot be queried");
            FT pc,pe,pk,pu,tc=default(FT),te,tk,tu;
            Check(GetProcessTimes(process.Handle,out pc,out pe,out pk,out pu)&&GetThreadTimes(thread,out tc,out te,out tk,out tu),"initial counters unavailable");
            processCreation=pc.Value;threadCreation=tc.Value;
            var metadata=new Dictionary<string,object>{{"schema",protocol},{"preparation",preparation},{"anchor_layout",anchorLayout},{"refresh_reuse",refreshReuse},{"run_id",run},{"fixture",fixture},{"role",role},{"samples",samples},{"warmups",warmups},{"source_bytes",identity.source_bytes},{"source_digest",identity.source_digest},{"pid",process.Id},{"client_pid",client},{"window_pid",windowPid},{"thread_id",threadId},{"process_creation_100ns",processCreation.ToString()},{"thread_creation_100ns",threadCreation.ToString()},{"stopwatch_frequency",Stopwatch.Frequency},{"logical_processors",Environment.ProcessorCount},{"binary_sha256",binary},{"source_commit",source}};
            if(protocol==6){metadata.Add("first_refresh",firstRefresh);metadata.Add("action",action);}
            metadata.Add("memory_observer_schema",1);
            Save(Path.Combine(directory,"metadata.json"),metadata);
            writer.WriteLine("ok,hello");
            while(true){
                pending=reader.ReadLineAsync();Await(pending,process,watch);string line=pending.Result;
                Check(line!=null&&line.Length<1024,"protocol ended before done");var p=line.Split(',');
                if(p[0]=="begin"){
                    Check(p.Length==6,"begin shape differs");long id=Number(p[1]),parent=Number(p[2]);
                    Check(id==++seq&&parent==(stack.Count==0?0:stack.Peek().id)&&stack.Count<16,"scope nesting differs");
                    var span=new Span{id=id,parent=parent,kind=p[3],sample=(int)Number(p[4]),stage=p[5]};
                    if(parent==0){Check(!framePending&&!resetPending&&!mappingSent&&workIndex==0,"sample/reset frame missing");
                        if(span.kind=="warmup"||span.kind=="sample"){Check(beforeKey==span.kind+","+span.sample,"before context missing");beforeKey="";}
                        rootCount++;}
                    Row(process,"begin",span,0,Read(process));stack.Push(span);writer.WriteLine("ok,"+id);
                }else if(p[0]=="end"){
                    Check(p.Length==3&&stack.Count>0&&Number(p[1])==stack.Peek().id,"end nesting differs");
                    var span=stack.Pop();Row(process,"end",span,Number(p[2]),Read(process));
                    if(stack.Count==0){lastRoot=span;framePending=span.kind!="control";}
                    writer.WriteLine("ok,"+span.id);
                }else if(p[0]=="work"){
                    Check(p.Length==7&&stack.Count==0&&framePending&&!mappingSent&&workIndex<workNames.Length&&contextKey=="frame,"+lastRoot.kind+","+lastRoot.sample&&p[1]==lastRoot.kind&&Number(p[2])==lastRoot.sample,"work boundary/identity differs");
                    Check(p[3]==workNames[workIndex]&&Number(p[4])<=1000000,"work membership differs");
                    Number(p[5]);Number(p[6]);
                    if(role=="total")Check(p[4]=="0"&&p[5]=="0"&&p[6]=="0","total contains helper work");
                    details.WriteLine(string.Join(",","work",run,p[1],p[2],"frame",p[3],p[4],p[5],p[6],"0","0"));workIndex++;writer.WriteLine("ok,work");
                }else if(p[0]=="mapping"){
                    Check(p.Length==7&&stack.Count==0&&!mappingSent&&p[1]==lastRoot.kind&&Number(p[2])==lastRoot.sample&&contextKey==p[3]+","+lastRoot.kind+","+lastRoot.sample,"mapping boundary/identity differs");
                    Check((p[3]=="frame"&&framePending&&workIndex==workNames.Length||p[3]=="reset"&&resetPending&&workIndex==0)&&Number(p[4])<=250000&&p[5]==p[6]&&p[5]!="0","independent mapping proof differs");
                    ulong fingerprint;Check(ulong.TryParse(p[5],out fingerprint),"mapping digest differs");
                    details.WriteLine(string.Join(",","mapping",run,p[1],p[2],p[3],"anchors",p[4],"0","0",p[5],p[6]));mappingSent=true;writer.WriteLine("ok,mapping");
                }else if(p[0]=="context"){
                    Check(p.Length==14&&stack.Count==0,"context boundary differs");
                    string key=p[1]+","+p[2];
                    if(p[3]=="before"){Check(!framePending&&!resetPending&&beforeKey=="","before context state differs");beforeKey=key;}
                    else {Check((p[3]=="frame"&&framePending||p[3]=="reset"&&resetPending)&&key==lastRoot.kind+","+lastRoot.sample&&contextKey=="","present context state differs");contextKey=p[3]+","+key;}
                    contexts.WriteLine(run+","+string.Join(",",p,1,13));writer.WriteLine("ok,context");
                }else if(p[0]=="frame"||p[0]=="reset"){
                    bool reset=p[0]=="reset";
                    Check(p.Length==11&&stack.Count==0&&(reset?resetPending:framePending)&&p[1]==lastRoot.kind&&Number(p[2])==lastRoot.sample&&p[7]=="1"&&p[8]=="1"&&p[10]=="1"&&contextKey==p[0]+","+p[1]+","+p[2],"frame/present identity differs");
                    Check(mappingSent&&(reset?workIndex==0:workIndex==workNames.Length),"frame preparation proof missing");
                    frames.WriteLine(run+","+string.Join(",",p));contextKey="";
                    // Post-reference frame/reset observations stay distinct from END.
                    Memory(process,p[0],lastRoot);
                    mappingSent=false;workIndex=0;
                    if(reset){resetPending=false;resetCount++;}else{frameCount++;framePending=false;resetPending=lastRoot.kind!="startup";}
                    writer.WriteLine("ok,"+p[0]);
                }else if(p[0]=="done"){
                    Check(p.Length==1&&stack.Count==0&&!framePending&&!resetPending&&!mappingSent&&workIndex==0&&beforeKey==""&&contextKey==""&&resetCount==samples+warmups&&frameCount==1+samples+warmups&&rootCount==4+samples+warmups,"done membership differs");
                    writer.WriteLine("ok,done");done=true;break;
                }else throw new Exception("Native unknown request");
            }
            var extra=reader.ReadLineAsync();var shutdown=Stopwatch.StartNew();
            while(!process.WaitForExit(20)){
                Guard(process,watch);
                if(extra.IsCompleted&&extra.GetAwaiter().GetResult()!=null)throw new Exception("Native unexpected request after done: "+extra.Result);
                if(shutdown.Elapsed.TotalSeconds>5)throw new TimeoutException("Native shutdown deadline (5 seconds)");
            }
            Check(extra.Wait(1000)&&extra.GetAwaiter().GetResult()==null,"trailing request after done/exit");
            exit=process.ExitCode;status=exit==0?"completed":"failed";
        }catch(Exception e){error=e.Message;status=e is TimeoutException?"timeout":e is OutOfMemoryException?"memory":"failed";}
        finally{
            try{
                if(!process.HasExited){
                    var completion=CompleteForcedExit(()=>process.Kill(true),process.WaitForExit,()=>process.ExitCode,error);
                    exit=completion.exit_code;exitAvailable=completion.exit_available;cleanupError=completion.cleanup_error;error=completion.error;
                    if(!exitAvailable)status="failed";
                }else{exit=process.ExitCode;exitAvailable=true;}
            }catch(Exception e){cleanupError=e.Message;error=(error.Length>0?error+"; ":"")+e.Message;status="failed";}
            long uiCpu=-1,processCpu=-1;try{if(thread!=IntPtr.Zero){var c=Read(process);uiCpu=c.tu+c.tk;processCpu=c.pu+c.pk;}}catch{}
            long processExit=0;
            try{FT created,exited,kernel,user;if(GetProcessTimes(process.Handle,out created,out exited,out kernel,out user)&&created.Value==processCreation)processExit=exited.Value;}catch{}
            Save(Path.Combine(directory,"process.json"),new{run_id=run,pid=process.Id,status=status,exit_code=exit,exit_available=exitAvailable,cleanup_error=cleanupError,done=done,elapsed_ms=watch.Elapsed.TotalMilliseconds,process_exit_100ns=processExit.ToString(),observed_peak_working_set_bytes=peak,timeout_seconds=90,shutdown_grace_seconds=5,max_working_set_bytes=1500000000,ui_cpu_100ns=uiCpu,process_cpu_100ns=processCpu,error=error});
        }
        return status=="completed"&&done&&exitAvailable;
    }
    public void Dispose(){trace.Dispose();frames.Dispose();contexts.Dispose();details.Dispose();memory.Dispose();pipe.Dispose();if(thread!=IntPtr.Zero){CloseHandle(thread);thread=IntPtr.Zero;}}
}
