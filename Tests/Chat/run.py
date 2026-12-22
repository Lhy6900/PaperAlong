"""Opt-in macOS stress test. Uses only synthetic text in a disposable, off-screen build."""
import argparse, json, os, signal, subprocess as sp, sys, time, tempfile, pathlib
P=pathlib.Path
here=P(__file__).resolve().parent
parser=argparse.ArgumentParser()
parser.add_argument("--size",type=int,default=9,help="number of sections per answer")
parser.add_argument("--wait",type=float,default=8,help="seconds before the local fixture responds")
parser.add_argument("--plain",action="store_true",help="exercise long plain text instead of formulas and tables")
parser.add_argument("--latest",action="store_true",help="watch the newest answer instead of reviewing question 7")
parser.add_argument("--ticks",action="store_true",help="navigate via the native scrubber")
args=parser.parse_args()
repo=here.parents[1]
workspace=tempfile.TemporaryDirectory(dir="/private/tmp",prefix="paperalong-stress-")
work=P(workspace.name)
src=work/"Source"
src.mkdir()
def build():
    for f in (repo/'Source').glob('*.swift'):
        if f.name!="main.swift": (src/f.name).write_bytes(f.read_bytes())
    def patch(name,old,new):
        path=src/name
        s=path.read_text()
        assert s.count(old)==1,(name,old)
        path.write_text(s.replace(old,new))
    # Keep production Store, Job, PDFKit view and UI. Only suppress activation, default writes and modal alerts.
    patch('Model.swift','let prefs=UserDefaults.standard','let prefs=MemoryDefaults()')
    patch('Brand.swift','ThemeStore(onChange:CompanionIcon.updateAppearance)','ThemeStore(defaults:prefs,onChange:CompanionIcon.updateAppearance)')
    patch('Intelligence.swift','''NSApp.activate(ignoringOtherApps:true)
        window?.makeKeyAndOrderFront(nil)''','''window?.alphaValue=0
            window?.setFrameOrigin(NSPoint(x:-12000,y:-10000))
            window?.orderBack(nil)''')
    patch('Views.swift','alert.runModal();s.error=""','print("Intercepted alert",err)')
    import shutil
    shutil.copytree(repo/'Source/Math',work/'Math')
    patch('Typeset.swift','let web=ArticleWebView(frame:.zero,configuration:config)','let web=ArticleWebView(frame:.zero,configuration:config);Bench.create(web)')
    patch('Typeset.swift','web.configuration.userContentController.removeAllScriptMessageHandlers()','Bench.removed+=1;web.configuration.userContentController.removeAllScriptMessageHandlers()')
    patch('Typeset.swift','loaded=true;update(webView)','Bench.loaded+=1;loaded=true;update(webView)')
    patch('Typeset.swift','let h=CGFloat(n.doubleValue)','Bench.resizes+=1;let h=CGFloat(n.doubleValue)')
    patch('Typeset.swift','if Self.needsTypesetting(content){','if Self.needsTypesetting(content) && !Bench.forceNative {')
    if (src/"QuestionTimeline.swift").exists():
        patch("QuestionTimeline.swift",'if let id=$0 {current=id}','if let id=$0 {current=id;Bench.current=1+(chat.thread.turns.firstIndex{$0.id==id} ?? -1); Bench.transitions.append(Bench.current)}')
    (src/'main.swift').write_bytes((here/'main.swift').read_bytes())
    (work/'bandu').write_bytes((here/'reader.py').read_bytes())
    (work/'bandu').chmod(0o700)
    cmd=["xcrun","swiftc","-swift-version","5","-target",os.uname().machine+"-apple-macosx14.0"]
    cmd+=["-D","PAPER_ALONG_11"]
    cmd+=["-j","4"]
    cmd+=[str(f) for f in sorted(src.glob('*.swift'))]+["-framework","SwiftUI","-framework","PDFKit","-framework","AppKit","-framework","WebKit","-o","harness"]
    sp.run(cmd,cwd=work,check=True)
build()
def run():
    run=P(tempfile.mkdtemp(dir=work,prefix="test-"))
    env={"HOME":str(run),"CFFIXED_USER_HOME":str(run),"TMPDIR":str(run)+"/","PATH":"/usr/bin:/bin",
         "BANDU_HOME":str(run),"LAYOUT":"5","BENCH_COUNT":str(args.size),"BENCH_WAIT":str(args.wait),"BENCH_PLAIN":str(int(args.plain)),"BENCH_NATIVE":"0","BENCH_LATEST":str(int(args.latest)),"BENCH_TICKS":str(int(args.ticks)),"PYTHONDONTWRITEBYTECODE":"1","LC_ALL":"en_US.UTF-8"}
    print("Running",run,flush=True)
    with (run/"run.log").open('w') as log:
        p=sp.Popen([str(work/"harness")],cwd=run,env=env,stdout=log,stderr=log,start_new_session=True)
        t=time.monotonic()
        try:
            while p.poll() is None:
                time.sleep(.06)
                if time.monotonic()-t>args.wait+70:
                    raise TimeoutError('Harness timeout')
        finally:
            if p.poll() is None:
                os.killpg(p.pid,signal.SIGTERM)
                p.wait(timeout=5)
    status=p.returncode
    print((run/'run.log').read_text(errors='replace'),flush=True)
    actions=[];live=set()
    if (run/'processes.jsonl').exists():
        for line in (run/'processes.jsonl').read_text().splitlines():
            item=json.loads(line);pid=item[0]
            if item[1]=='start':
                live.add(pid);actions.append(item[2:])
            else: live.discard(pid)
    remaining=[]
    for pid in live:
        try: os.kill(pid,0);remaining.append(pid)
        except ProcessLookupError: pass
    launches={action:sum(x[0]==action for x in actions) for action in ['ask','visuals','generate','prepare']}
    print("CLI executions",launches,"still alive",remaining,flush=True)

    assert status==0 and not remaining and launches['ask']==1 and launches['prepare']==0
    result=json.loads((run/'result.json').read_text())
    assert not result['errors'] and not result['retainedChat'] and not result['openChats']
run()
