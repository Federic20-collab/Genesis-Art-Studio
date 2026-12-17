// SPDX-License-Identifier: 0BSD
module mcp_tests;

import assistant.catalog;
import assistant.paint : paintTool;
import assistant.server : Server,PaintLines;
import assistant.tools : callTool;
import studio.document : liveLineBytes;
import core.sys.windows.windef;
import core.sys.windows.winbase;
import std.algorithm : canFind, startsWith;
import std.array : split;
import std.base64 : Base64;
import std.bitmanip : bigEndianToNative;
import std.conv : to;
import std.file : readText, thisExePath;
import std.json : parseJSON;
import std.path : dirName, buildPath;
import std.process : pipeProcess, Redirect, Config, wait;

private J request(string method, J params, int id = 1)
{
    params["_meta"] = obj("io.modelcontextprotocol/protocolVersion", "2026-07-28",
                          "io.modelcontextprotocol/clientCapabilities", obj());
    return obj("jsonrpc", "2.0", "id", id, "method", method, "params", params);
}

private J input(string name, J args, int id = 1)
{
    return request("tools/call", obj("name", "studio_" ~ name, "arguments", args), id);
}

// Use a private, process-specific endpoint, independent of the artist's editor.
private void pipeChecks()
{
    import assistant.pipe : openTestPipe;
    const name = "\\\\.\\pipe\\GenesisArtStudio.Test."w ~ GetCurrentProcessId().to!wstring ~ "\0"w;
    auto stop = CreateEventW(null,true,false,null);
    assert(stop);
    scope(exit) CloseHandle(stop);
    auto host = CreateNamedPipeW(name.ptr,PIPE_ACCESS_DUPLEX | FILE_FLAG_FIRST_PIPE_INSTANCE,
                                 PIPE_TYPE_BYTE | 8,1,128,128,0,null);
    assert(host != INVALID_HANDLE_VALUE);
    scope(exit) CloseHandle(host);
    auto first = openTestPipe(name.ptr,stop);
    scope(exit) CloseHandle(first);
    void reject(string reason)
    {
        try
        {
            auto unwanted = openTestPipe(name.ptr,stop);
            CloseHandle(unwanted);
            assert(false,"A second client connected while the first held the pipe");
        }
        catch (Exception ex) { assert(ex.msg.canFind(reason),ex.msg); }
    }
    const start = GetTickCount();
    reject("No command was sent");
    assert(GetTickCount()-start >= 250);
    SetEvent(stop);
    reject("cancelled");
    DWORD available;
    assert(PeekNamedPipe(host,null,0,null,&available,null) && available == 0);
}

private void protocol()
{
    J[] replies;
    int attempts;
    auto server = new Server(false, delegate J(HANDLE cancelled, J tool, J args) {
        ++attempts;
        throw new Exception("Unavailable");
    }, (reply) { replies ~= reply; });
    scope(exit) server.finish();

    void error(J reply, int code) { assert(reply["error"]["code"].integer == code); }
    error(server.handle(obj("jsonrpc", "2.0", "id", 1, "method", "tools/list")), -32600);
    error(server.handle(request("other", obj())), -32601);
    auto pending = input("status", obj());
    assert(server.handle(pending).type == Kind.null_);
    error(server.handle(pending), -32600);
    auto cancel = obj("jsonrpc", "2.0", "method", "notifications/cancelled", "params", obj("requestId", 1));
    assert(server.handle(cancel).type == Kind.null_);
    assert(server.processNext() && !attempts && !replies.length);
    foreach (i; 1 .. 17) assert(server.handle(input("status", obj(), i)).type == Kind.null_);
    assert(server.handle(input("status", obj(), 17))["result"]["isError"].boolean);
    while (server.processNext()) {}
    assert(attempts == 16 && replies.length == 16 && replies[0]["result"]["isError"].boolean);

    auto reader = new Server(true, delegate J(HANDLE cancelled, J tool, J args) {
        assert(false, "Inspection and invalid messages must stay offline");
    }, (reply) { replies ~= reply; });
    scope(exit) reader.finish();
    replies = null;
    reader.accept(`{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{}}}`);
    reader.accept(`{"jsonrpc":"2.0","method":"notifications/initialized"}`);
    reader.accept(`{"jsonrpc":"2.0","id":2,"method":"tools/list"}`);
    reader.accept(input("remove", obj("revision", 1, "id", 1)).toString);
    reader.accept(request("server/discover", obj()).toString);
    reader.accept(request("tools/list", obj()).toString);
    reader.accept(request("ping", obj()).toString);
    auto bad = request("ping", obj());
    bad["params"]["_meta"]["io.modelcontextprotocol/protocolVersion"] = "unknown";
    reader.accept(bad.toString);
    reader.accept("{broken}");
    reader.accept((new char[65537]).idup);
    reader.accept("\xff");
    reader.accept(request("ping", obj()).toString);
    assert(replies.length == 11);
    assert(replies[0]["result"]["protocolVersion"].str == "2025-11-25");
    auto tools = replies[1]["result"]["tools"].array;
    assert(tools.length == 17);
    foreach (tool; tools)
    {
        assert(tool["annotations"]["readOnlyHint"].boolean);
        if (tool["name"].str == "studio_guides")
            assert(tool["inputSchema"]["properties"]["face"]["type"].str == "boolean" &&
                   tool["inputSchema"]["properties"]["eyeCenters"]["type"].str == "boolean");
        if (tool["name"].str == "studio_preview")
            assert(tool["inputSchema"]["properties"]["grayscale"]["type"].str == "boolean");
        assert(["studio_scene","studio_pose","studio_preview","studio_inspect_pixel","studio_check_seam","studio_status","studio_capacity","studio_selection","studio_objects","studio_get",
                "studio_palette","studio_sample","studio_brushes","studio_layers","studio_guides","studio_find_color","studio_measure"].canFind(tool["name"].str));
    }
    error(replies[2], -32602);
    assert(replies[3]["result"]["supportedVersions"][0].str == "2026-07-28");
    assert(replies[4]["result"]["cacheScope"].str == "private");
    assert(replies[5]["result"]["resultType"].str == "complete");
    error(replies[6], -32022);
    error(replies[7], -32700);
    error(replies[8], -32600);
    error(replies[9], -32700);
    assert(replies[10]["result"]["resultType"].str == "complete");
    assert(!reader.processNext());
}

int main()
{
    try { runTests(); return 0; }
    catch (Throwable failure)
    {
        auto line = failure.file ~ "(" ~ failure.line.to!string ~ ") " ~ failure.msg ~ "\n";
        DWORD wrote;
        WriteFile(GetStdHandle(STD_ERROR_HANDLE), line.ptr, cast(uint)line.length, &wrote, null);
        return 1;
    }
}

private void runTests()
{
    protocol();
    pipeChecks();
    // Only the private standard-stream fixture can receive test commands.
    auto fixture = buildPath(thisExePath.dirName, "bridge_fixture.exe");
    auto child = pipeProcess([fixture], Redirect.stdin | Redirect.stdout, null, Config.suppressConsole);
    scope(exit)
    {
        child.stdin.close();
        assert(wait(child.pid) == 0, "The fixture could not reopen the saved drawing");
    }
    int sends;
    string idsOverride, statusOverride,lastNative;
    string send(string line)
    {
        assert(line.length < liveLineBytes && !line.canFind('\n') && !line.canFind('\r') && !line.canFind('\0'));
        ++sends;lastNative=line;
        if (line == "ids" && idsOverride.length) return idsOverride;
        if (line == "status" && statusOverride.length) return statusOverride;
        line ~= "\n";
        DWORD n;
        assert(WriteFile(child.stdin.windowsHandle, line.ptr, cast(uint)line.length, &n, null) && n == line.length);
        char[liveLineBytes] buffer = void;
        uint used;
        while (used < buffer.length)
        {
            assert(ReadFile(child.stdout.windowsHandle, buffer.ptr + used, cast(uint)buffer.length - used, &n, null) && n);
            used += n;
            if (buffer[used-1] == '\n') return buffer[0..used-1].idup;
        }
        assert(false, "Fixture reply exceeded the Live limit");
    }

    J reply;
    {
        assert(send("fixture-paint") == "ready");
        auto paint = new Server(false,(cancel,tool,args)=>paintTool(&send,tool,args),
            (value){reply=value;},true);
        scope(exit) paint.finish();
        auto list = paint.handle(request("tools/list",obj()))["result"]["tools"].array;
        assert(list.length==4 && list[0]["inputSchema"]["required"].array.length==0);
        J runPaint(string name,J args,bool error=false)
        {
            reply = paint.handle(request("tools/call",obj("name","paint_"~name,"arguments",args)));
            if (reply.type==Kind.null_) assert(paint.processNext());
            assert(reply.has("result"),reply.toString);
            auto result = reply["result"];
            auto txt = result["content"][0]["text"].str;
            assert(result["isError"].boolean==error,name~" "~txt);
            return error ? J(txt) : parseJSON(txt);
        }
        auto info = runPaint("info",obj());
        assert(info["mode"].str=="live" && info["revision"].integer==0 && info["session"].integer==713);
        assert(info["plane"].integer==0 && info["layer"].integer==0 && !info["onMask"].boolean &&
            !info["alphaLocked"].boolean && !info["masked"].boolean && !info["graded"].boolean &&
            info["blend"].integer==0 && info["layerOpacity"].integer==100);
        auto mark = obj("session",713,"revision",0,"id",1,"plane",0,"size",512,
            "tip",2,"rgb","#BA3300","points",[obj("x",256,"y",256,"pressure",1)]);
        mark["linked"]=true;
        runPaint("stroke",mark,true);
        assert(runPaint("info",obj())["revision"].integer==0);
        mark["linked"]=false;
        assert(runPaint("stroke",mark)["revision"].integer==1);
        assert(runPaint("stroke",mark)["duplicate"].boolean);
        auto area = obj("session",713,"revision",1,"x",0,"y",0,"width",512,"height",512);
        auto before = sends;
        auto view = runPaint("view",area);
        assert(view["pixelWidth"].integer==512 && sends>before+1);
        auto png = Base64.decode(reply["result"]["content"][1]["data"].str);
        assert(png.length==view["total"].integer && png[0..8]==[137,80,78,71,13,10,26,10] &&
               png[$-8..$-4]==[73,69,78,68]);
        foreach (i;0..5)
        {
            const x = [0,511,0,511,128][i], y = [0,0,511,511,128][i];
            mark = obj("session",713,"revision",1+i,"id",2+i,"plane",0,"size",6,
                "rgb","#BA3300","points",[obj("x",x,"y",y)]);
            Sleep([3,1,6,2,4][i]);
            assert(runPaint("stroke",mark)["revision"].integer==2+i);
            auto pixel = runPaint("sample",obj("session",713,"revision",2+i,"x",x,"y",y));
            assert(pixel["argb"].get!uint==0xffba3300 && pixel["planeValue"]==pixel["argb"]);
        }
        runPaint("view",area,true);
        area["revision"]=6;
        import std.file : write;
        runPaint("view",area);
        write("page.png",Base64.decode(reply["result"]["content"][1]["data"].str));
        area["x"]=120; area["width"]=20; area["y"]=119; area["height"]=21;
        area["edge"]=10;
        foreach (mode;0..4)
        {
            area["mode"]=mode;
            view = runPaint("view",area);
            assert(view["pixelWidth"].integer==10 && view["pixelHeight"].integer==10 &&
                view["crop"]==J([120,119,140,140]) && view["revision"].integer==6);
            auto first = reply["result"]["content"][1]["data"].str;
            write("crop"~mode.to!string~".png",Base64.decode(first));
            runPaint("view",area);
            assert(reply["result"]["content"][1]["data"].str==first);
        }
        import core.sys.windows.winnt : LARGE_INTEGER;
        import std.algorithm : sort;
        LARGE_INTEGER hz;
        assert(QueryPerformanceFrequency(&hz) && hz.QuadPart>0);
        uint now()
        {
            LARGE_INTEGER n;
            assert(QueryPerformanceCounter(&n));
            return cast(uint)n.QuadPart;
        }
        uint[][5] timings;
        foreach (i;0..1000)
        {
            const line = "paint-stroke 713 "~(6+i).to!string~" "~(7+i).to!string~
                " 0 0 #134591 0 4 1 1 1 0.1 12 0 1 "~(i%400+22).to!string~" "~
                (20+12*(i/400)).to!string~" 1 0";
            if (i%43==0) Sleep(1+i%4);
            const sent = now();
            auto receipt = send(line);
            const ack = now();
            auto r = parseJSON(receipt);
            assert(r["revision"].integer==7+i);
            const receive = r["received"].get!uint-sent, saved = r["durable"].get!uint-sent;
            const frame = r["frame"].get!uint-sent;
            assert(receive<=saved && saved<=frame && frame<=ack-sent);
            timings[0]~=receive; timings[1]~=saved; timings[2]~=frame; timings[3]~=ack-sent;
            if (i%50==0)
            {
                assert(parseJSON(send(line))["duplicate"].boolean);
                auto result = send("paint-view 713 "~(7+i).to!string~" 0 0 64 64 64 2");
                timings[4]~=now()-ack;
                assert(parseJSON(result)["pixelWidth"].integer==64);
            }
        }
        string profile="Paint Live   1,000 marks, 720 x 460 Direct2D, median / P95 us from submit";
        foreach (i, label;["receive","durable","frame","ack","retry + preview after ack"])
        {
            auto t = timings[i];
            sort(t);
            auto us = (uint ticks)=> (ticks*1_000_000UL/hz.QuadPart).to!string;
            profile~="   "~label~" "~us(t[t.length/2])~"/"~us(t[(t.length*95-1)/100]);
        }
        profile~="\n";
        DWORD written;
        assert(WriteFile(GetStdHandle(STD_OUTPUT_HANDLE),profile.ptr,cast(uint)profile.length,&written,null));
        auto advanced=info["brush"];
        advanced["session"]=713; advanced["plane"]=0; advanced["smooth"]=.25;
        advanced["sampleVisible"]=true;
        advanced["points"]=[obj("x",14,"y",21,"ms",0),obj("x",72,"y",41,"ms",150)];
        foreach (i;0..5)
        {
            advanced["tip"]=5+i; advanced["id"]=1007+i; advanced["revision"]=1006+i;
            assert(runPaint("stroke",advanced)["revision"].integer==1007+i);
        }
        advanced["angle"]=8;
        const sentBefore=sends;
        runPaint("stroke",advanced,true);
        assert(sentBefore==sends);
        assert(send("fixture-takeover")=="revoked");
        runPaint("stroke",mark,true);
        assert(send("fixture-project")=="ready");
        auto projection=runPaint("info",obj());
        assert(projection["mapping"].str=="block" && projection["camera"].integer==0);
        auto stripe=obj("session",714,"revision",1,"id",1,"plane",0,"linked",true,
            "size",24,"rgb","#F49B12","points",[obj("x",133,"y",178),obj("x",251,"y",178,"ms",60)]);
        runPaint("stroke",stripe,true);
        stripe["projected"]=true;
        stripe["tip"]=7;
        runPaint("stroke",stripe,true);
        stripe["tip"]=0;
        assert(runPaint("stroke",stripe)["revision"].integer==2);
        assert(runPaint("stroke",stripe)["duplicate"].boolean);
        foreach (x;[191,192])
        {
            auto pixel=runPaint("sample",obj("session",714,"revision",2,"x",x,"y",178));
            assert(pixel["hit"].boolean && pixel["face"].integer==x-191 &&
                pixel["uv"][0].integer==(x==191?123:251) && pixel["planeValue"].get!uint==0xfff49b12);
        }
        foreach(mode;[0,2,5])
        {
            runPaint("view",obj("session",714,"revision",2,"x",160,"y",158,"width",64,"height",40,"mode",mode));
            write("projection"~mode.to!string~".png",Base64.decode(reply["result"]["content"][1]["data"].str));
        }
        assert(send("fixture-takeover")=="revoked");
        runPaint("info",obj(),true);
        // Two independent adapter sessions share one synthetic saved task.
        assert(send("fixture-task")=="ready");
        auto task=runPaint("info",obj());
        assert(task["task"]["name"].str=="Cotton fold" && task["task"]["sameTarget"].boolean &&
            task["lastEditId"].integer==0 && task["plane"].integer==1 && task["scope"]==J([64,64,128,128]));
        auto dab=obj("session",715,"revision",0,"id",1,"plane",1,"size",24,"tip",1,
            "rgb","#176FA5","points",[obj("x",52,"y",52),obj("x",144,"y",144,"ms",40)]);
        auto firstResult=runPaint("stroke",dab);
        auto canonical=lastNative;
        assert(firstResult["revision"].integer==1);
        auto rect=obj("session",715,"revision",1,"x",64,"y",64,"width",64,"height",64,"mode",2);
        runPaint("view",rect);
        auto pngA=reply["result"]["content"][1]["data"].str;
        auto measured=runPaint("sample",obj("session",715,"revision",1,"x",96,"y",96))["planeValue"].get!uint;
        assert(send("fixture-takeover")=="revoked");
        assert(send("fixture-next-client")=="ready");
        auto text=new PaintLines(false,true,&send);
        auto second=new PaintLines(false,false,&send);
        auto locked=new PaintLines(true,true,&send);
        auto blocked=sends;
        auto capability=text.exchange(obj("name","discover").toString)["result"];
        assert(capability["tools"].array.length==3 && !capability["imageOutput"].boolean &&
            capability["visualReview"].str=="unavailable");
        assert(!text.exchange(obj("name","paint_view","arguments",rect).toString)["ok"].boolean);
        assert(!locked.exchange(obj("name","paint_stroke","arguments",dab).toString)["ok"].boolean);
        assert(!text.exchange("{").field("ok").boolean && !text.exchange("[]")["ok"].boolean && sends==blocked);
        auto resume=text.exchange(obj("name","paint_info").toString)["result"];
        assert(resume["task"]==task["task"] && resume["session"].integer==716 &&
            resume["scope"]==task["scope"] && resume["revision"].integer==0);
        assert(!text.exchange(obj("name","paint_stroke","arguments",dab).toString)["ok"].boolean);
        dab["session"]=716;
        auto again=text.exchange(obj("name","paint_stroke","arguments",dab).toString);
        import std.string : replace;
        assert(again["ok"].boolean && again["result"]["changed"]==firstResult["changed"] &&
            lastNative==canonical.replace("paint-brush 715 ","paint-brush 716 "));
        auto lookup=obj("session",716,"revision",1,"x",96,"y",96);
        auto sample=text.exchange(obj("name","paint_sample","arguments",lookup).toString);
        assert(sample["ok"].boolean && sample["result"]["planeValue"].get!uint==measured &&
            measured==0x8e176fa5,sample.toString);
        lookup["x"]=63;
        assert(!text.exchange(obj("name","paint_sample","arguments",lookup).toString)["ok"].boolean);
        rect["session"]=716;
        auto image=second.exchange(obj("name","paint_view","arguments",rect).toString);
        assert(image["ok"].boolean && image["result"]["image"].str==pngA);
        assert(second.exchange(obj("name","paint_info").toString)["result"]["lastEditId"].integer==1);
        assert(send("fixture-takeover")=="revoked");
        assert(!second.exchange(obj("name","paint_info").toString)["ok"].boolean);
        assert(send("fixture-rollback")=="ready");
        auto original=runPaint("info",obj());
        assert(original["task"]==task["task"] && original["mode"].str=="inspect" &&
            original["revision"].integer==0 && original["lastEditId"].integer==0);
        assert(runPaint("sample",obj("session",717,"revision",0,"x",96,"y",96))["planeValue"].integer==0);
        assert(send("fixture-takeover")=="revoked");
    }
    import assistant.review : SceneBook;
    auto scenes = new SceneBook;
    auto execute = (HANDLE cancel, J tool, J args) => callTool(&send, tool, args, scenes);
    auto emit = (J value) { reply = value; };
    auto server = new Server(false, execute, emit);
    scope(exit) server.finish();
    auto tools = server.handle(request("tools/list", obj()))["result"]["tools"].array;
    assert(tools.length == 89);
    bool[string] called;
    long revision = 100;
    J call(string name, J args = J.init, bool fails = false)
    {
        if (args.type == Kind.null_) args = obj();
        reply = server.handle(input(name, args));
        if (reply.type == Kind.null_) assert(server.processNext());
        assert(reply.has("result"), reply.toString);
        auto result = reply["result"];
        auto text = result["content"][0]["text"].str;
        assert(!text.startsWith("Too many calls."), name ~ " " ~ text);
        assert(result["isError"].boolean == fails, name ~ " " ~ args.toString ~ " " ~ text);
        if (fails) return J(text);
        called[name] = true;
        return parseJSON(text);
    }
    J edit(string name, J args)
    {
        args["revision"] = revision;
        auto result = call(name, args);
        assert(result["revision"].integer == revision+1 && result["result"].str == "saved", name);
        ++revision;
        return result;
    }
    void reject(string name, J args)
    {
        if (!args.has("revision")) args["revision"] = revision;
        call(name, args, true);
    }
    J get(int id) { return call("get", obj("id", id))["object"]; }
    string drawing() { return readText("bridge-test.genart"); }
    void point(J xy, double x, double y)
    {
        assert(xy[0].get!double == x && xy[1].get!double == y, xy.toString);
    }
    string render(J args, uint width, uint height)
    {
        auto start = sends;
        auto text = call("preview", args);
        assert(text["revision"].integer == revision && !text.has("image"));
        if (args.has("variants")) assert(text["variants"] == args["variants"]);
        else assert(!text.has("variants"));
        if (args.field("grayscale",J(false)).boolean) assert(text["grayscale"].boolean);
        else assert(!text.has("grayscale"));
        if (args.field("trim",J(false)).boolean)
        {
            assert(text["trim"].boolean && text["background"].str == "transparent");
            const pixels = text["pixels"].array;
            assert(pixels.length == 2 && pixels[0].integer > 0 && pixels[1].integer > 0 &&
                   pixels[0].integer <= width && pixels[1].integer <= height);
            if (args.has("output"))
            {
                assert(text["output"]["width"].integer == width && text["output"]["height"].integer == height);
                assert(pixels[0].integer < width && pixels[1].integer < height);
            }
            width = cast(uint)pixels[0].integer;
            height = cast(uint)pixels[1].integer;
        }
        else if (args.has("output"))
        {
            assert(!text.has("scale") && !text.has("crop") && text["output"]["width"].integer == width &&
                   text["output"]["height"].integer == height &&
                   text["output"]["anchor"] == args["output"].field("anchor",J("center")) &&
                   text["background"] == args.field("background",J("transparent")));
        }
        else if (args.has("pixelWidth") || args.has("pixelHeight"))
        {
            const side = args.has("pixelWidth") ? "pixelWidth" : "pixelHeight";
            assert(!text.has("output") && !text.has("scale") && text.has("crop") && text[side] == args[side]);
        }
        else assert(!text.has("output") && text.has("crop") && text.has("scale"));
        auto image = reply["result"]["content"][1];
        assert(image["type"].str == "image" && image["mimeType"].str == "image/png");
        auto png = Base64.decode(image["data"].str);
        assert(bigEndianToNative!uint(png[16..20]) == width && bigEndianToNative!uint(png[20..24]) == height);
        assert(sends-start == 1+(png.length+5999)/6000);
        if (width == 1600) assert(png.length > 6000);
        return image["data"].str;
    }

    J captureScene(int[] protect = null)
    {
        auto args = obj("action","capture","revision",revision);
        if (protect.length) args["protect"] = protect;
        return call("scene",args)["reference"];
    }
    J changesSince(J reference, int offset = 0)
    {
        return call("scene",obj("action","compare","revision",revision,"reference",reference,"offset",offset));
    }
    auto initial = call("status");
    auto blankRef = captureScene();
    auto blankReview = changesSince(blankRef);
    assert(blankReview["total"].integer == 0 && blankReview["pixels"]["silhouetteIoU"].type == Kind.null_);
    foreach (i; 0 .. 4) captureScene();
    reject("scene",obj("action","compare","reference",blankRef));
    reject("scene",obj("action","capture","protect",[1]));
    reject("scene",obj("action","compare"));
    reject("scene",obj("action","inspect","offset",1));
    reject("scene",obj("action","inspect","revision",revision-1));
    assert(initial["revision"].integer == revision && initial["objects"].integer == 0);
    assert(initial["canvas"]["width"].integer == 1600 && !initial.has("incomingCanvas"));
    enum mismatchReply = "ok 100 page-mismatch objects 559 selected 178 updates 0 canvas 2400 3200 incoming ";
    statusOverride = mismatchReply ~ "4200 8000";
    auto held = call("status");
    assert(held["state"].str == "page-mismatch" && held["canvas"] == obj("width",2400,"height",3200) &&
           held["incomingCanvas"] == obj("width",4200,"height",8000));
    foreach (suffix; ["2400 3200","2400 0","100 8193","200 300 extra",""])
    {
        statusOverride = mismatchReply ~ suffix;
        call("status",obj(),true);
    }
    statusOverride = null;
    const baseline = drawing();
    auto hiddenPose = call("pose");
    assert(hiddenPose["mode"].str == "hidden" && !hiddenPose["joints"].object.length &&
           hiddenPose["proportions"].type == Kind.null_);
    auto poseMove = obj("revision",revision,"poseRevision",hiddenPose["poseRevision"],
                        "joint","left-elbow","position",[620,330]);
    assert(call("pose_move",poseMove,true).str.canFind("Ctrl+Shift+F9"));
    assert(send("fixture-toggle-pose") == "toggled");
    auto standing = call("pose");
    assert(standing["mode"].str == "editing" && standing["joints"].object.length == 16 &&
           standing["revision"].integer == revision && call("status")["state"].str == "paused");
    poseMove["poseRevision"] = standing["poseRevision"];
    auto stanceRef = captureScene();
    auto adjusted = call("pose_move",poseMove);
    auto poseChange = changesSince(stanceRef);
    assert(poseChange["total"].integer==0 && poseChange["anatomy"]["moved"].array.canFind(J("left-wrist")) &&
           !poseChange["anatomy"]["moved"].array.canFind(J("right-wrist")));
    reject("scene",obj("action","inspect","poseRevision",standing["poseRevision"]));
    assert(adjusted["revision"].integer == revision && adjusted["undo"].integer == 1 &&
           adjusted["joints"]["left-wrist"] != standing["joints"]["left-wrist"] &&
           adjusted["joints"]["right-wrist"] == standing["joints"]["right-wrist"]);
    point(adjusted["joints"]["left-elbow"],620,330);
    assert(call("pose_move",poseMove,true).str.canFind("studio_pose"));
    poseMove["poseRevision"] = adjusted["poseRevision"];
    poseMove["single"] = true;
    poseMove["position"] = [640,345];
    auto isolated = call("pose_move",poseMove);
    assert(isolated["joints"]["left-wrist"] == adjusted["joints"]["left-wrist"]);
    poseMove["poseRevision"] = isolated["poseRevision"];
    poseMove["position"] = [1601,20];
    assert(call("pose_move",poseMove,true).str.canFind("canvas"));
    poseMove["joint"] = "unknown";
    call("pose_move",poseMove,true);
    assert(call("pose") == isolated && !isolated["pivot"].boolean && isolated["pins"].str == "off");
    auto turn = obj("revision",revision,"poseRevision",isolated["poseRevision"],
                    "joint","left-elbow","position",[635,355],"motion","pivot");
    turn["single"] = true;
    call("pose_move",turn,true);
    turn["single"] = false;
    auto turnedPose = call("pose_move",turn);
    assert(turnedPose["joints"]["left-wrist"] != isolated["joints"]["left-wrist"] &&
           turnedPose["joints"]["left-shoulder"] == isolated["joints"]["left-shoulder"] &&
           !turnedPose["pivot"].boolean && turnedPose["pins"].str == "off");
    auto plant = obj("revision",revision,"poseRevision",turnedPose["poseRevision"],
                     "joint","pelvis","position",[810,530],"motion","plant-right");
    assert(send("fixture-lock-pose") == "locked");
    assert(call("pose_move",plant,true).str.canFind("studio_pose"));
    auto protectedPose = call("pose");
    assert(protectedPose["pins"].str == "left" && protectedPose["pivot"].boolean);
    plant["poseRevision"] = protectedPose["poseRevision"];
    auto anchored = call("pose_move",plant);
    assert(anchored["pins"].str == "left" && anchored["pivot"].boolean);
    foreach (side; ["left","right"])
    {
        assert(anchored["joints"][side~"-ankle"] == standing["joints"][side~"-ankle"]);
        assert(anchored["joints"][side~"-knee"] != standing["joints"][side~"-knee"]);
    }
    plant["poseRevision"] = anchored["poseRevision"];
    plant["position"] = [800,280];
    plant["motion"] = "plant-both";
    assert(call("pose_move",plant,true).str.canFind("reach"));
    assert(call("pose") == anchored && drawing() == baseline);
    plant["position"] = [815,540];
    plant["motion"] = "plant-left";
    auto leftOnly = call("pose_move",plant);
    assert(leftOnly["joints"]["left-ankle"] == anchored["joints"]["left-ankle"] &&
           leftOnly["joints"]["right-ankle"] != anchored["joints"]["right-ankle"]);
    assert(leftOnly["bends"].object.length == 4 && leftOnly["bends"]["left-knee"]["side"].str == "auto");
    auto reachPose = obj("revision",revision,"poseRevision",leftOnly["poseRevision"],
        "joint","left-ankle","position",leftOnly["joints"]["left-ankle"],"motion","reach",
        "bend",obj("joint","left-knee","side","right","maxDegrees",120));
    assert(send("fixture-limit-pose") == "limited");
    assert(call("pose_move",reachPose,true).str.canFind("studio_pose"));
    auto limited = call("pose");
    assert(limited["bends"]["left-knee"]["maxDegrees"].integer == 90 &&
           limited["bends"]["left-knee"]["side"].str == "right");
    reachPose["poseRevision"] = limited["poseRevision"];
    auto reapplied = call("pose_move",reachPose);
    assert(reapplied["joints"]["left-ankle"] == limited["joints"]["left-ankle"] &&
           reapplied["joints"]["left-hip"] == limited["joints"]["left-hip"] &&
           reapplied["bends"]["left-knee"]["actualSide"].str == "right" &&
           reapplied["bends"]["left-knee"]["degrees"].integer <= 90 &&
           reapplied["bends"]["left-knee"]["maxDegrees"].integer == 90);
    reachPose["poseRevision"] = reapplied["poseRevision"];
    reachPose["bend"] = obj("joint","left-knee","side","left");
    assert(call("pose_move",reachPose,true).str.canFind("bend"));
    foreach (bad; [obj("joint","left-knee","maxDegrees",16),obj("joint","left-knee","side","wrong"),
                   obj("joint","left-knee"),obj("joint","left-ankle","side","right")])
    {
        reachPose["bend"] = bad;
        call("pose_move",reachPose,true);
    }
    assert(call("pose") == reapplied && drawing() == baseline);
    auto feetRequest = obj("revision",revision,"poseRevision",reapplied["poseRevision"],"action","add");
    assert(reapplied["feet"].type == Kind.null_);
    auto feetDown = call("pose_feet",feetRequest);
    assert(feetDown == call("pose") && feetDown["joints"] == reapplied["joints"] &&
           feetDown["feet"]["left"].str == "sole" && feetDown["feet"]["right"].str == "sole" &&
           feetDown["feet"]["points"].object.length == 4 && feetDown["feet"]["support"].array.length == 2);
    assert(call("pose_feet",feetRequest,true).str.canFind("studio_pose"));
    auto step = obj("revision",revision,"poseRevision",feetDown["poseRevision"],"side","left",
                    "height",52,"toe",18,"sole",8,"depth",-9);
    auto shoes = call("pose_contact",step);
    const shoe = shoes["feet"]["profiles"]["left"];
    assert(shoes == call("pose") && shoe["profile"]["edge"].array.length == 10 &&
           shoe["depth"].integer == -9 && shoes["feet"]["left"].str == "below" &&
           shoes["feet"]["right"].str == "sole" && shoes["joints"] == feetDown["joints"]);
    call("pose_contact",step,true);
    auto neutral = obj("revision",revision,"poseRevision",shoes["poseRevision"],"side","left",
                       "height",0,"toe",16,"sole",5,"depth",0,"roll",0);
    auto resetFeet = call("pose_contact",neutral);
    assert(resetFeet["feet"] == feetDown["feet"]);
    feetRequest["poseRevision"] = resetFeet["poseRevision"];
    feetRequest["action"] = "lift-left";
    auto oneFoot = call("pose_feet",feetRequest);
    assert(oneFoot["feet"]["left"].str == "air" && oneFoot["feet"]["right"].str == "sole" &&
           oneFoot["feet"]["support"] != feetDown["feet"]["support"] && oneFoot["joints"] == feetDown["joints"]);
    feetRequest["poseRevision"] = oneFoot["poseRevision"];
    feetRequest["action"] = "lift-right";
    auto floating = call("pose_feet",feetRequest);
    assert(floating["feet"]["support"].type == Kind.null_ && !floating["feet"]["pelvisInside"].boolean);
    auto floorRequest = obj("revision",revision,"poseRevision",floating["poseRevision"],"action","floor","floorY",800);
    auto belowFloor = call("pose_feet",floorRequest);
    assert(belowFloor["feet"]["left"].str == "below" && belowFloor["feet"]["support"].type == Kind.null_);
    floorRequest["poseRevision"] = belowFloor["poseRevision"];
    floorRequest["floorY"] = 990.5;
    auto lowered = call("pose_feet",floorRequest);
    assert(lowered["feet"]["floorY"].get!double == 990.5);
    auto toeRequest = obj("revision",revision,"poseRevision",lowered["poseRevision"],"action","left-toe");
    call("pose_feet",toeRequest,true);
    toeRequest["position"] = [640.0,990.5];
    auto onToe = call("pose_feet",toeRequest);
    assert(onToe["feet"]["left"].str == "toe" && onToe["joints"] == reapplied["joints"],onToe.toString);
    point(onToe["feet"]["points"]["left-toe"],640,990.5);
    toeRequest["poseRevision"] = onToe["poseRevision"];
    toeRequest["pair"] = true;
    toeRequest["position"] = [650,900];
    auto shiftedFoot = call("pose_feet",toeRequest);
    assert(shiftedFoot["feet"]["points"]["left-heel"] != onToe["feet"]["points"]["left-heel"]);
    feetRequest["poseRevision"] = shiftedFoot["poseRevision"];
    feetRequest["action"] = "remove";
    auto feetRemoved = call("pose_feet",feetRequest);
    assert(feetRemoved["feet"].type == Kind.null_ && feetRemoved["joints"] == reapplied["joints"] &&
           feetRemoved["bends"] == reapplied["bends"] && drawing() == baseline);
    feetRequest["poseRevision"] = feetRemoved["poseRevision"];
    feetRequest["action"] = "add";
    auto support = call("pose_feet",feetRequest);
    auto resizeGuide = obj("revision",revision,"poseRevision",support["poseRevision"]);
    const beforeSizes = sends;
    assert(call("pose_proportions",resizeGuide,true).str.canFind("shoulders"));
    resizeGuide["hips"] = 0;
    call("pose_proportions",resizeGuide,true);
    assert(sends == beforeSizes);
    resizeGuide["hips"] = 164;
    resizeGuide["torso"] = 286.5;
    resizeGuide["shoulders"] = 240;
    auto made = call("pose_proportions",resizeGuide);
    assert(made == call("pose") && made["feet"] == support["feet"] && made["pins"] == support["pins"] &&
           made["undo"].integer == support["undo"].integer+1 && made["revision"].integer == revision);
    foreach (side; ["left","right"])
        assert(made["joints"][side~"-ankle"] == support["joints"][side~"-ankle"]);
    foreach (key; ["shoulders","hips","torso"])
    {
        const err = made["proportions"][key].get!double-resizeGuide[key].get!double;
        assert(err > -0.01 && err < 0.01);
    }
    assert(call("pose_proportions",resizeGuide,true).str.canFind("studio_pose"));
    resizeGuide["poseRevision"] = made["poseRevision"];
    resizeGuide["torso"] = 3000;
    assert(call("pose_proportions",resizeGuide,true).str.canFind("canvas"));
    assert(call("pose") == made && drawing() == baseline);
    assert(made["forms"].type == Kind.null_);
    auto formRequest = obj("revision",revision,"poseRevision",made["poseRevision"],"action","add");
    auto shells = call("pose_forms",formRequest);
    assert(shells == call("pose") && shells["joints"] == made["joints"] && shells["feet"] == made["feet"] &&
           shells["forms"]["ribs"]["width"].integer == 85 &&
           shells["forms"]["pelvis"]["projection"]["center"].array.length == 2);
    assert(call("pose_forms",formRequest,true).str.canFind("studio_pose"));
    formRequest["poseRevision"] = shells["poseRevision"];
    const formSends = sends;
    formRequest["turn"] = -25;
    call("pose_forms",formRequest,true);
    formRequest["action"] = "pelvis";
    formRequest["width"] = 161;
    call("pose_forms",formRequest,true);
    assert(sends == formSends);
    formRequest["width"] = 120;
    formRequest["height"] = 35;
    formRequest["depth"] = 75;
    auto turnedGuide = call("pose_forms",formRequest);
    auto pelvicForm = turnedGuide["forms"]["pelvis"];
    auto dimensions = pelvicForm["projection"]["size"].array;
    assert(turnedGuide == call("pose") && turnedGuide["joints"] == made["joints"] &&
           turnedGuide["feet"] == made["feet"] && turnedGuide["forms"]["ribs"] == shells["forms"]["ribs"] &&
           turnedGuide["undo"].integer == shells["undo"].integer+1 && pelvicForm["turn"].integer == -25 &&
           dimensions[0].get!double > 196.79 && dimensions[0].get!double < 196.81 &&
           dimensions[2].get!double > 147.59 && dimensions[2].get!double < 147.61);
    feetRequest["action"] = "remove";
    feetRequest["poseRevision"] = turnedGuide["poseRevision"];
    auto bare = call("pose_feet",feetRequest);
    assert(bare["forms"] == turnedGuide["forms"] && bare["feet"].type == Kind.null_);
    formRequest = obj("revision",revision,"poseRevision",bare["poseRevision"],"action","ribs","turn",30);
    auto turnedRibs = call("pose_forms",formRequest);
    assert(turnedRibs["forms"]["ribs"]["turn"].integer == 30 && turnedRibs["forms"]["pelvis"] == pelvicForm);
    assert(turnedRibs["forms"]["view"]["pitch"].integer == 15 &&
           turnedRibs["forms"]["view"]["focalPixels"].type == Kind.null_);
    auto look = obj("revision",revision,"poseRevision",turnedRibs["poseRevision"]);
    const beforeView = sends;
    call("pose_view",look,true);
    look["pitch"] = -61;
    call("pose_view",look,true);
    look["pitch"] = 30;
    look["perspective"] = 101;
    call("pose_view",look,true);
    assert(sends == beforeView);
    look["perspective"] = 60;
    auto abovePose = call("pose_view",look);
    const aboveView = abovePose["forms"]["view"];
    assert(abovePose == call("pose") && aboveView["pitch"].integer == 30 &&
           aboveView["perspective"].integer == 60 &&
           aboveView["horizonY"].get!double < aboveView["focus"][1].get!double &&
           abovePose["joints"] == turnedRibs["joints"] &&
           abovePose["undo"].integer == turnedRibs["undo"].integer+1);
    assert(call("pose_view",look,true).str.canFind("studio_pose"));
    look = obj("revision",revision,"poseRevision",abovePose["poseRevision"],"pitch",-30);
    auto belowPose = call("pose_view",look);
    auto belowView = belowPose["forms"]["view"];
    assert(belowView["perspective"].integer == 60 && belowView["pitch"].integer == -30 &&
           belowView["horizonY"].get!double > belowView["focus"][1].get!double &&
           belowPose["joints"] == turnedRibs["joints"] && drawing() == baseline);
    foreach (part; ["ribs","pelvis"])
    {
        auto up = abovePose["forms"][part]["projection"];
        auto down = belowPose["forms"][part]["projection"];
        assert(up["center"] == down["center"] && up["size"] == down["size"] &&
               up["front"][1].get!double > down["front"][1].get!double &&
               up["rimCenter"] != up["center"] && up["depthWeights"].array.length == 3);
    }
    auto headRequest = obj("revision",revision,"poseRevision",belowPose["poseRevision"],"action","add");
    assert(belowPose["headGuide"].type == Kind.null_);
    auto frontal = call("pose_head",headRequest);
    assert(frontal["headGuide"]["tilt"].integer == 0 && frontal["headGuide"]["spacing"].integer == 50 &&
           frontal["headGuide"]["leftEye"][1] == frontal["headGuide"]["rightEye"][1] &&
           frontal["forms"] == belowPose["forms"] && frontal == call("pose"));
    assert(call("pose_head",headRequest,true).str.canFind("studio_pose"));
    headRequest["poseRevision"] = frontal["poseRevision"];
    headRequest["tilt"] = 20;
    call("pose_head",headRequest,true);
    headRequest["action"] = "set";
    headRequest["tilt"] = 61;
    call("pose_head",headRequest,true);
    headRequest["tilt"] = -30;
    headRequest["turn"] = 25;
    headRequest["eyeLevel"] = 52;
    headRequest["spacing"] = 43;
    auto tilted = call("pose_head",headRequest);
    auto faceGuide = tilted["headGuide"];
    assert(tilted["undo"].integer == frontal["undo"].integer+1 &&
           tilted["joints"] == frontal["joints"] && tilted["forms"] == frontal["forms"] &&
           faceGuide["tilt"].integer == -30 && faceGuide["turn"].integer == 25 &&
           faceGuide["spacing"].integer == 43 && faceGuide["eyeLevel"].integer == 52 &&
           faceGuide["leftEye"][1].get!double > faceGuide["eyeLineCenter"][1].get!double &&
           faceGuide["eyeLineCenter"][1].get!double > faceGuide["rightEye"][1].get!double &&
           faceGuide["crown"][0].get!double < faceGuide["chin"][0].get!double);
    headRequest["poseRevision"] = tilted["poseRevision"];
    assert(call("pose_head",headRequest) == tilted && drawing() == baseline);
    assert(faceGuide["features"].type == Kind.null_);
    auto marksRequest = obj("revision",revision,"poseRevision",tilted["poseRevision"],"action","add");
    auto withMarks = call("pose_face",marksRequest);
    auto defaults = withMarks["headGuide"]["features"];
    assert(withMarks == call("pose") && defaults["noseLevel"].integer == 70 &&
           defaults["mouthLevel"].integer == 83 && defaults["mouthWidth"].integer == 32 &&
           defaults["earLevel"].integer == 59 && defaults["earHeight"].integer == 22 &&
           !defaults["leftEar"]["far"].boolean && defaults["rightEar"]["far"].boolean);
    assert(call("pose_face",marksRequest,true).str.canFind("studio_pose"));
    marksRequest["poseRevision"] = withMarks["poseRevision"];
    marksRequest["mouthWidth"] = 20;
    call("pose_face",marksRequest,true);
    marksRequest["action"] = "set";
    marksRequest["earHeight"] = 37;
    call("pose_face",marksRequest,true);
    marksRequest["earHeight"] = 26;
    marksRequest["noseLevel"] = 54;
    assert(call("pose_face",marksRequest,true).str.canFind("four"));
    assert(call("pose") == withMarks);
    marksRequest["noseLevel"] = 66;
    marksRequest["mouthLevel"] = 81;
    marksRequest["earLevel"] = 57;
    auto tuned = call("pose_face",marksRequest);
    auto marks = tuned["headGuide"]["features"];
    assert(tuned["joints"] == tilted["joints"] && tuned["forms"] == tilted["forms"] &&
           tuned["undo"].integer == withMarks["undo"].integer+1 &&
           tuned["headGuide"]["leftEye"] == faceGuide["leftEye"] &&
           tuned["headGuide"]["rightEye"] == faceGuide["rightEye"] &&
           marks["nose"] != defaults["nose"] && marks["mouthCenter"] != defaults["mouthCenter"] &&
           marks["mouthLeft"][0].get!double < marks["mouthCenter"][0].get!double &&
           marks["mouthCenter"][0].get!double < marks["mouthRight"][0].get!double &&
           marks["leftEar"]["center"] != defaults["leftEar"]["center"] &&
           marks["rightEar"]["top"][1].get!double < marks["rightEar"]["base"][1].get!double);
    marksRequest["poseRevision"] = tuned["poseRevision"];
    assert(call("pose_face",marksRequest) == tuned && drawing() == baseline);
    auto changedWidth = call("pose_face",obj("action","set","revision",revision,
        "poseRevision",tuned["poseRevision"],"mouthWidth",44));
    auto wider = changedWidth["headGuide"]["features"];
    assert(wider["nose"] == marks["nose"] && wider["mouthCenter"] == marks["mouthCenter"] &&
           wider["mouthLeft"] != marks["mouthLeft"] && wider["mouthRight"] != marks["mouthRight"] &&
           wider["leftEar"] == marks["leftEar"] && wider["rightEar"] == marks["rightEar"]);
    // Give the pitch cases a fresh MCP client. The Studio fixture, its
    // drawing and both revisions persist across the client boundary.
    server.finish();
    server = new Server(false,execute,emit);
    assert(call("pose") == changedWidth);
    assert(changedWidth["headGuide"]["pitch"].integer == 0 &&
           changedWidth["headGuide"]["visible"].object.length == 15);
    auto pitchRequest = obj("action","set","revision",revision,
                            "poseRevision",changedWidth["poseRevision"],"pitch",41);
    call("pose_head",pitchRequest,true);
    assert(call("pose") == changedWidth);
    pitchRequest["pitch"] = 30;
    auto upHead = call("pose_head",pitchRequest);
    auto upGuide = upHead["headGuide"];
    assert(upHead == call("pose") && upHead["joints"] == changedWidth["joints"] &&
           upHead["forms"] == changedWidth["forms"] && upHead["feet"] == changedWidth["feet"] &&
           upHead["undo"].integer == changedWidth["undo"].integer+1 &&
           upGuide["pitch"].integer == 30 && upGuide["tilt"].integer == -30 && upGuide["turn"].integer == 25 &&
           upGuide["features"]["noseLevel"].integer == 66 && upGuide["features"]["mouthWidth"].integer == 44 &&
           upGuide["visible"]["chin"].boolean && !upGuide["visible"]["crown"].boolean &&
           upGuide["visible"]["leftEar"].boolean && !upGuide["visible"]["rightEar"].boolean &&
           upGuide["visible"]["nose"].boolean && upGuide["visible"]["mouthCenter"].boolean &&
           upGuide["eyeLineCenter"][1].get!double < changedWidth["headGuide"]["eyeLineCenter"][1].get!double);
    assert(call("pose_head",pitchRequest,true).str.canFind("studio_pose"));
    pitchRequest["poseRevision"] = upHead["poseRevision"];
    assert(call("pose_head",pitchRequest) == upHead);
    pitchRequest["pitch"] = -40;
    auto downHead = call("pose_head",pitchRequest);
    auto downGuide = downHead["headGuide"];
    assert(downGuide["visible"]["crown"].boolean && !downGuide["visible"]["chin"].boolean &&
           downGuide["eyeLineCenter"][1].get!double > changedWidth["headGuide"]["eyeLineCenter"][1].get!double &&
           downGuide["features"]["mouthCenter"] != upGuide["features"]["mouthCenter"] &&
           downGuide["features"]["rightEar"]["far"].boolean == !downGuide["visible"]["rightEar"].boolean &&
           downHead["forms"] == upHead["forms"] && drawing() == baseline);
    pitchRequest["poseRevision"] = downHead["poseRevision"];
    pitchRequest["pitch"] = 0;
    auto levelHead = call("pose_head",pitchRequest);
    assert(levelHead["headGuide"] == changedWidth["headGuide"]);
    auto clearedMarks = call("pose_face",obj("action","remove","revision",revision,
        "poseRevision",levelHead["poseRevision"]));
    assert(clearedMarks["headGuide"] == faceGuide);
    marksRequest["poseRevision"] = clearedMarks["poseRevision"];
    assert(call("pose_face",marksRequest,true).str.canFind("action add"));
    pitchRequest["poseRevision"] = clearedMarks["poseRevision"];
    pitchRequest["pitch"] = 20;
    auto bareHead = call("pose_head",pitchRequest);
    assert(bareHead["headGuide"]["features"].type == Kind.null_ &&
           bareHead["headGuide"]["visible"].object.length == 5 && bareHead["headGuide"]["pitch"].integer == 20);
    // Exercise both optional guide combinations against the same Studio session.
    J checkPalms(J before)
    {
        assert(before["palms"].type == Kind.null_);
        auto request = obj("action","add","revision",revision,"poseRevision",before["poseRevision"]);
        auto hands = call("pose_palms",request);
        assert(hands == call("pose") && hands["joints"] == before["joints"] &&
               hands["headGuide"] == before["headGuide"] && hands["forms"] == before["forms"]);
        foreach (side; ["left","right"])
        {
            auto palm = hands["palms"][side];
            assert(palm["angle"].integer == 0 && palm["width"].integer == 34 && palm["length"].integer == 42 &&
                   palm["wrist"].integer == 64 && palm["projection"]["wrist"] == before["joints"][side ~ "-wrist"] &&
                   palm["projection"]["edgeA"] != palm["projection"]["edgeB"]);
        }
        assert(call("pose_palms",request,true).str.canFind("studio_pose"));
        request["poseRevision"] = hands["poseRevision"];
        request["angle"] = 20;
        call("pose_palms",request,true);
        request["action"] = "left";
        request["length"] = 76;
        call("pose_palms",request,true);
        request["length"] = 46;
        request["width"] = 37;
        request["wrist"] = 58;
        auto left = call("pose_palms",request);
        const count = hands["undo"].integer;
        assert(left["undo"].integer == (count == 32 ? count : count+1) && left["poseRevision"] != hands["poseRevision"]);
        assert(left["palms"]["right"] == hands["palms"]["right"]);
        assert(left["palms"]["left"]["projection"]["knuckles"] != hands["palms"]["left"]["projection"]["knuckles"]);
        request["poseRevision"] = left["poseRevision"];
        assert(call("pose_palms",request) == left);
        auto right = call("pose_palms",obj("action","right","revision",revision,
                          "poseRevision",left["poseRevision"],"angle",-25));
        assert(right["palms"]["left"] == left["palms"]["left"] &&
               right["palms"]["right"]["angle"].integer == -25 && right["joints"] == before["joints"]);
        // Keep this independent hand-tool group within the client request budget.
        server.finish();
        server = new Server(false,execute,emit);
        assert(right["palms"]["left"]["bases"].type == Kind.null_);
        auto addBases = obj("action","add","revision",revision,"poseRevision",right["poseRevision"]);
        auto fingers = call("pose_bases",addBases);
        assert(fingers == call("pose") && fingers["joints"] == right["joints"]);
        foreach (side; ["left","right"])
        {
            auto palm = fingers["palms"][side];
            auto projection = palm["projection"];
            assert(palm["bases"]["index"].integer == 12 && palm["bases"]["flip"].integer == 0 &&
                   projection["bases"].object.length == 4);
            foreach (axis; 0 .. 2)
            {
                const a = projection["edgeA"][axis].get!double, b = projection["edgeB"][axis].get!double;
                const t = side == "left" ? 0.12 : 0.88;
                const delta = projection["bases"]["index"][axis].get!double - (a+(b-a)*t);
                assert(delta > -0.001 && delta < 0.001);
            }
        }
        assert(call("pose_bases",addBases,true).str.canFind("studio_pose"));
        auto spacing = obj("revision",revision,"poseRevision",fingers["poseRevision"],"action","left","index",32);
        assert(call("pose_bases",spacing,true).str.canFind("10 percentage"));
        spacing["middle"] = 48;
        spacing["flip"] = 1;
        auto flipped = call("pose_bases",spacing);
        assert(flipped["palms"]["right"] == fingers["palms"]["right"] &&
               flipped["palms"]["left"]["bases"]["flip"].integer == 1 &&
               flipped["palms"]["left"]["projection"]["bases"]["little"] ==
               fingers["palms"]["left"]["projection"]["bases"]["index"]);
        spacing["poseRevision"] = flipped["poseRevision"];
        assert(call("pose_bases",spacing) == flipped);
        auto setRight = obj("revision",revision,"poseRevision",flipped["poseRevision"],"action","right",
                            "ring",59,"little",91);
        auto both = call("pose_bases",setRight);
        assert(both["palms"]["right"]["bases"]["ring"].integer == 59 &&
               both["palms"]["left"] == flipped["palms"]["left"]);
        setRight["poseRevision"] = both["poseRevision"];
        setRight["flip"] = 2;
        call("pose_bases",setRight,true);
        assert(both["palms"]["left"]["fingers"].type == Kind.null_);
        auto extend = obj("revision",revision,"poseRevision",both["poseRevision"],"action","add");
        auto tips = call("pose_fingers",extend);
        assert(tips == call("pose") && tips["joints"] == both["joints"] && tips["headGuide"] == both["headGuide"]);
        foreach (side; ["left","right"])
        {
            auto palm = tips["palms"][side];
            auto projection = palm["projection"];
            assert(palm["fingers"]["middleLength"].integer == 92 &&
                   palm["fingers"]["littleSpread"].integer == 12 && projection["tips"].object.length == 4 &&
                   projection["bases"] == both["palms"][side]["projection"]["bases"]);
            foreach (name; ["index","middle","ring","little"])
                assert(projection["bases"][name] != projection["tips"][name]);
        }
        assert(call("pose_fingers",extend,true).str.canFind("studio_pose"));
        auto adjust = obj("revision",revision,"poseRevision",tips["poseRevision"],"action","left",
                          "indexLength",100,"indexSpread",40);
        assert(call("pose_fingers",adjust,true).str.canFind("tips in order"));
        adjust["indexSpread"] = -18;
        auto longer = call("pose_fingers",adjust);
        assert(longer["palms"]["right"] == tips["palms"]["right"] &&
               longer["palms"]["left"]["fingers"]["indexLength"].integer == 100);
        foreach (name; ["index","middle","ring","little"])
        {
            auto was = tips["palms"]["left"]["projection"]["tips"][name];
            assert((was != longer["palms"]["left"]["projection"]["tips"][name]) == (name == "index"));
        }
        adjust["poseRevision"] = longer["poseRevision"];
        assert(call("pose_fingers",adjust) == longer);
        adjust["action"] = "right";
        adjust["indexLength"] = 151;
        call("pose_fingers",adjust,true);
        adjust["indexLength"] = 78;
        auto finalTips = call("pose_fingers",adjust);
        assert(finalTips["palms"]["left"] == longer["palms"]["left"] &&
               finalTips["palms"]["right"]["fingers"]["indexSpread"].integer == -18);
        assert(finalTips["palms"]["left"]["fingerBends"].type == Kind.null_);
        auto bends = obj("revision",revision,"poseRevision",finalTips["poseRevision"],"action","add");
        auto straight = call("pose_finger_bends",bends);
        assert(straight == call("pose") && straight["joints"] == finalTips["joints"]);
        foreach (side; ["left","right"])
        {
            auto palm = straight["palms"][side];
            auto projection = palm["projection"];
            assert(palm["fingerBends"].object.length == 8 && palm["fingerBends"]["middleFar"].integer == 0 &&
                   projection["fingerJoints"].object.length == 4 &&
                   projection["tips"] == finalTips["palms"][side]["projection"]["tips"]);
            foreach (name; ["index","middle","ring","little"])
                assert(projection["fingerJoints"][name]["near"] != projection["fingerJoints"][name]["far"]);
        }
        assert(call("pose_finger_bends",bends,true).str.canFind("studio_pose"));
        auto curl = obj("revision",revision,"poseRevision",straight["poseRevision"],"action","left",
                        "indexNear",90,"indexFar",0);
        assert(call("pose_finger_bends",curl,true).str.canFind("tips in order"));
        curl["indexNear"] = -30;
        auto handRef = captureScene();
        auto flexed = call("pose_finger_bends",curl);
        auto handChange = changesSince(handRef)["anatomy"]["hands"].array;
        assert(handChange.canFind(J("left.fingerBends")) && handChange.canFind(J("left.projection")) &&
               !handChange.canFind(J("right.projection")));
        assert(flexed["palms"]["right"] == straight["palms"]["right"] &&
               flexed["palms"]["left"]["fingerBends"]["indexNear"].integer == -30);
        curl["poseRevision"] = flexed["poseRevision"];
        assert(call("pose_finger_bends",curl) == flexed);
        curl["indexFar"] = -66;
        call("pose_finger_bends",curl,true);
        curl["indexFar"] = -20;
        auto hooked = call("pose_finger_bends",curl);
        auto p = hooked["palms"]["left"]["projection"];
        auto previous = flexed["palms"]["left"]["projection"];
        assert(p["fingerJoints"] == previous["fingerJoints"] && p["bases"] == previous["bases"]);
        foreach (name; ["index","middle","ring","little"])
            assert((p["tips"][name] != previous["tips"][name]) == (name == "index"));
        curl["action"] = "right";
        curl["poseRevision"] = hooked["poseRevision"];
        auto bentPair = call("pose_finger_bends",curl);
        assert(bentPair["palms"]["left"] == hooked["palms"]["left"] &&
               bentPair["palms"]["right"]["fingerBends"]["indexFar"].integer == -20);
        server.finish();
        server = new Server(false,execute,emit);
        assert(bentPair["palms"]["left"]["thumb"].type == Kind.null_);
        auto addThumbs = obj("revision",revision,"poseRevision",bentPair["poseRevision"],"action","add");
        auto thumbs = call("pose_thumbs",addThumbs);
        assert(thumbs == call("pose") && thumbs["palms"]["right"]["thumb"]["length"].integer == 105);
        call("pose_thumbs",addThumbs,true);
        auto oppose = obj("revision",revision,"poseRevision",thumbs["poseRevision"],"action","left",
                          "root",85,"length",175,"angle",-75,"bend",28,"pinch",2);
        call("pose_thumbs",oppose,true);
        oppose["pinch"] = 1;
        auto closed = call("pose_thumbs",oppose);
        auto projection = closed["palms"]["left"]["projection"];
        assert(projection["thumb"]["contact"].boolean && projection["thumb"]["tip"] == projection["tips"]["index"] &&
               closed["palms"]["right"] == thumbs["palms"]["right"]);
        oppose["poseRevision"] = closed["poseRevision"];
        assert(call("pose_thumbs",oppose) == closed);
        oppose["action"] = "right";
        oppose["length"] = 40;
        oppose["root"] = 10;
        auto bothThumbs = call("pose_thumbs",oppose);
        assert(bothThumbs["palms"]["left"] == closed["palms"]["left"] &&
               !bothThumbs["palms"]["right"]["projection"]["thumb"]["contact"].boolean);
        auto enableShape = obj("revision",revision,"poseRevision",bothThumbs["poseRevision"],"action","add");
        assert(bothThumbs["palms"]["left"]["handShape"].type == Kind.null_);
        auto shaped = call("pose_hand_shape",enableShape);
        assert(shaped == call("pose") && shaped["palms"]["right"]["handShape"]["arc"].integer == 14);
        call("pose_hand_shape",enableShape,true);
        auto profile = obj("revision",revision,"poseRevision",shaped["poseRevision"],"action","left",
                           "arc",18,"taper",70,"flare",34,"thumbWidth",26,"indexWidth",22,
                           "middleWidth",24,"ringWidth",17,"littleWidth",7);
        call("pose_hand_shape",profile,true);
        profile["littleWidth"] = 13;
        auto outlined = call("pose_hand_shape",profile);
        auto shapedPalm = outlined["palms"]["left"];
        auto knots = shapedPalm["projection"]["outline"]["knots"].array;
        assert(knots.length == 51 && knots[5]["at"] == shapedPalm["projection"]["thumb"]["tip"] &&
               knots[14]["at"] == shapedPalm["projection"]["tips"]["index"] &&
               knots[44]["at"] == shapedPalm["projection"]["tips"]["little"] &&
               knots[1]["incoming"] != knots[1]["outgoing"] && shapedPalm["handShape"].object.length == 8 &&
               shapedPalm["handShape"]["littleWidth"].integer == 13 &&
               outlined["palms"]["right"] == shaped["palms"]["right"]);
        profile["poseRevision"] = outlined["poseRevision"];
        assert(call("pose_hand_shape",profile) == outlined);
        auto prop = obj("revision",revision,"poseRevision",outlined["poseRevision"],"side","left");
        call("pose_contact",prop,true);
        prop["order"] = 1;
        prop["gap"] = 41;
        call("pose_contact",prop,true);
        prop["gap"] = 17;
        prop["slide"] = -20;
        prop["tilt"] = 20;
        auto held = call("pose_contact",prop);
        auto hand = held["palms"]["left"];
        assert(held == call("pose") && hand["grip"]["gap"].integer == 17 &&
               hand["projection"]["card"]["behind"].str == "thumb" &&
               hand["projection"]["card"]["corners"].array.length == 4 &&
               hand["projection"]["card"]["indexTarget"] == shapedPalm["projection"]["tips"]["index"] &&
               hand["projection"]["card"]["thumbTarget"] != hand["projection"]["card"]["indexTarget"] &&
               held["palms"]["right"] == outlined["palms"]["right"]);
        call("pose_contact",prop,true);
        prop["poseRevision"] = held["poseRevision"];
        assert(call("pose_contact",prop) == held);
        auto remove = obj("revision",revision,"poseRevision",held["poseRevision"],"action","remove");
        auto plainThumbs = call("pose_hand_shape",remove);
        assert(plainThumbs["palms"] == bothThumbs["palms"]);
        remove["poseRevision"] = plainThumbs["poseRevision"];
        auto removed = call("pose_thumbs",remove);
        assert(removed["palms"] == bentPair["palms"]);
        enableShape["poseRevision"] = removed["poseRevision"];
        assert(call("pose_hand_shape",enableShape,true).str.canFind("studio_pose_thumbs"));
        remove["poseRevision"] = removed["poseRevision"];
        auto unbent = call("pose_finger_bends",remove);
        assert(unbent["palms"] == finalTips["palms"]);
        curl["poseRevision"] = unbent["poseRevision"];
        assert(call("pose_finger_bends",curl,true).str.canFind("action add"));
        remove["poseRevision"] = unbent["poseRevision"];
        auto bareBases = call("pose_fingers",remove);
        assert(bareBases["palms"] == both["palms"]);
        bends["poseRevision"] = bareBases["poseRevision"];
        assert(call("pose_finger_bends",bends,true).str.canFind("studio_pose_fingers"));
        adjust["poseRevision"] = bareBases["poseRevision"];
        assert(call("pose_fingers",adjust,true).str.canFind("action add"));
        remove["poseRevision"] = bareBases["poseRevision"];
        auto plain = call("pose_bases",remove);
        assert(plain["palms"] == right["palms"] && plain["headGuide"] == right["headGuide"]);
        extend["poseRevision"] = plain["poseRevision"];
        assert(call("pose_fingers",extend,true).str.canFind("studio_pose_bases"));
        spacing["poseRevision"] = plain["poseRevision"];
        assert(call("pose_bases",spacing,true).str.canFind("action add"));
        auto off = call("pose_palms",obj("action","remove","revision",revision,"poseRevision",plain["poseRevision"]));
        addBases["poseRevision"] = off["poseRevision"];
        assert(call("pose_bases",addBases,true).str.canFind("studio_pose_palms"));
        assert(off["palms"].type == Kind.null_ && off["headGuide"] == before["headGuide"] && drawing() == baseline);
        request["poseRevision"] = off["poseRevision"];
        assert(call("pose_palms",request,true).str.canFind("action add"));
        return off;
    }
    server.finish();
    server = new Server(false,execute,emit);
    pitchRequest["poseRevision"] = checkPalms(bareHead)["poseRevision"];
    pitchRequest["pitch"] = 0;
    look["poseRevision"] = call("pose_head",pitchRequest)["poseRevision"];
    look["pitch"] = 15;
    look["perspective"] = 0;
    auto normalPose = call("pose_view",look);
    assert(normalPose["forms"] == turnedRibs["forms"]);
    auto clearedForms = call("pose_forms",obj("revision",revision,"poseRevision",normalPose["poseRevision"],
                                             "action","remove"));
    assert(clearedForms["forms"].type == Kind.null_ && clearedForms["joints"] == made["joints"]);
    look["poseRevision"] = clearedForms["poseRevision"];
    assert(call("pose_view",look,true).str.canFind("action add"));
    formRequest["poseRevision"] = clearedForms["poseRevision"];
    assert(call("pose_forms",formRequest,true).str.canFind("action add") && drawing() == baseline);
    assert(clearedForms["headGuide"] == faceGuide && normalPose["headGuide"] == faceGuide);
    auto noHead = call("pose_head",obj("revision",revision,"poseRevision",clearedForms["poseRevision"],"action","remove"));
    assert(noHead["headGuide"].type == Kind.null_ && noHead["joints"] == tilted["joints"]);
    noHead = checkPalms(noHead);
    server.finish();
    server = new Server(false,execute,emit);
    marksRequest["poseRevision"] = noHead["poseRevision"];
    assert(call("pose_face",marksRequest,true).str.canFind("studio_pose_head"));
    headRequest["poseRevision"] = noHead["poseRevision"];
    assert(call("pose_head",headRequest,true).str.canFind("action add"));
    assert(send("fixture-toggle-pose") == "toggled");
    assert(call("pose")["mode"].str == "tracing" && call("status") == initial && drawing() == baseline);
    const beforeCapacity = sends;
    auto room = call("capacity");
    assert(sends == beforeCapacity+1 && drawing() == baseline && room["revision"].integer == revision);
    assert(room["objects"] == obj("used",0,"limit",2048,"free",2048) &&
           room["layers"] == obj("used",1,"limit",128,"free",127));
    assert(room["canvas"] == obj("width",1600,"height",1000,"maxEdge",8192));
    assert(room["closedPaths"] == obj("mostAnchors",0,"anchorLimit",16,"atLimit",0,"firstAtLimit",J.init));
    assert(!room["undo"].integer && !room["redo"].integer && room["historyLimit"].integer == 128);
    assert(!room.has("historyMemory") && !room.has("gradients"));
    auto emptyStops = call("capacity",obj("gradients",true))["gradients"];
    assert(emptyStops == obj("mostStops",0,"stopLimit",8,"atLimit",0,"firstAtLimit",J.init));
    call("capacity",obj("gradients",1),true);
    auto memory = call("capacity",obj("historyMemory",true))["historyMemory"];
    assert(memory["usedBytes"].integer > 0 && memory["usedBytes"].integer < 256*1024 &&
           memory["budgetBytes"].integer == 12*1024*1024 && drawing() == baseline);
    call("capacity",obj("historyMemory",2),true);
    const beforeGuides = sends;
    auto guides = call("guides");
    assert(sends == beforeGuides+1 && drawing() == baseline && guides["revision"].integer == revision);
    assert(guides["canvas"] == initial["canvas"] && !guides["visible"].boolean &&
           !guides["landmarksVisible"].boolean && guides["halfDivisions"].boolean);
    assert(guides["heightInHeads"].get!double == 7.5 && guides["marginPercent"].integer == 6);
    assert(guides["columns"].array.length == 3 && guides["columns"][1]["view"].str == "side" &&
           guides["columns"][1]["centerX"].get!double == 800);
    assert(guides["levels"].array.length == 16 && guides["levels"][0]["y"].get!double == 60 &&
           guides["levels"][15]["y"].get!double == 940);
    assert(guides["landmarks"]["knees"]["percent"].integer == 75 &&
           guides["landmarks"]["knees"]["y"].get!double == 720);
    assert(!guides.has("face") && !guides.has("faceVisible"));
    call("guides",obj("face","yes"),true);
    call("guides",obj("eyeCenters",1),true);
    call("guides",obj("waist",50),true);
    assert(sends == beforeGuides+1);
    assert(call("preview",obj("trim",true),true).str.canFind("No visible pixels to trim"));
    // Four original rectangles. The front paint is translucent, a reveal
    // mask restricts it, and an invisible opaque shape must never be picked.
    {
        int panel(string name, int layer, int x, int y, int right, int bottom, int opacity)
        {
            return cast(int)edit("create_shape",obj("name",name,"layer",layer,
                "fill",layer == 1 ? "#146BA3" : "#FFB120","fillOpacity",opacity,
                "nodes",[obj("anchor",[x,y]),obj("anchor",[right,y]),
                         obj("anchor",[right,bottom]),obj("anchor",[x,bottom])]))["id"].integer;
        }
        const back = panel("Base",1,100,80,260,200,100);
        edit("layer",obj("action","add","layer",2,"name","Overlay"));
        const front = panel("Light",2,140,90,240,180,50);
        edit("group",obj("ids",[front],"group","Éclat & light"));
        const hidden = panel("Hidden",2,50,40,300,220,100);
        edit("visible",obj("id",hidden,"visible",false));
        edit("layer",obj("action","mask","layer",2));
        const gate = panel("Window",3,170,100,230,155,100);
        edit("layer",obj("action","reveal","layer",3));
        const original = drawing();
        auto budget = call("capacity");
        auto state = call("status");
        server.finish();
        server = new Server(true,execute,emit);
        J inspect(J image, int x, int y, bool fails = false)
        {
            return call("inspect_pixel",obj("revision",image["revision"],"previewId",image["mapping"]["previewId"],
                        "x",x,"y",y),fails);
        }
        auto maskRef = captureScene([front,gate]);
        auto unchanged = changesSince(maskRef);
        assert(unchanged["total"].integer==0 && unchanged["protectedChanges"].integer==0 &&
               unchanged["pixels"]["changedCells"].integer==0 && unchanged["pixels"]["silhouetteIoU"].get!double==1 &&
               unchanged["layerEffects"].integer==2 && !unchanged["layersChanged"].boolean,unchanged.toString);
        auto full = call("preview",obj("scale",100));
        assert(full["mapping"]["source"] == obj("x",0,"y",0,"width",1600,"height",1000));
        auto hit = inspect(full,180,110);
        point(hit["document"],180.5,110.5);
        assert(hit["artAlpha"].integer == 255 && hit["state"].str == "ambiguous",hit.toString);
        auto parts = hit["contributors"].array;
        assert(parts.length == 3 && parts[0]["id"].integer == gate && parts[0]["maskFor"].integer == 2 &&
               parts[1]["id"].integer == front && parts[1]["layer"].integer == 2 &&
               parts[1]["group"].str == "Éclat & light" && parts[1]["layerMask"].str == "reveal" &&
               parts[2]["id"].integer == back && hit["nextOffset"].type == Kind.null_,hit.toString);
        auto baseOnly = inspect(full,150,110);
        assert(baseOnly["state"].str == "single" && baseOnly["count"].integer == 1 &&
               baseOnly["contributors"][0]["id"].integer == back,baseOnly.toString);
        auto empty = inspect(full,60,55);
        assert(empty["state"].str == "transparent" && !empty["artAlpha"].integer &&
               !empty["contributors"].array.length);
        auto rect = obj("x",100,"y",60,"width",160,"height",150);
        auto cropped = call("preview",obj("crop",rect,"scale",200));
        assert(cropped["mapping"]["source"] == rect && cropped["mapping"]["scale"].get!double == 2);
        auto close = inspect(cropped,161,101);
        point(close["document"],180.75,110.75);
        assert(close["contributors"] == hit["contributors"]);
        assert(inspect(full,180,110)==hit);
        inspect(cropped,320,0,true);
        auto fitted = call("preview",obj("output",obj("width",800,"height",800)));
        assert(inspect(full,180,110,true).str.canFind("out of date"));
        assert(fitted["mapping"]["padding"]["y"].get!double == 150);
        auto fitPoint = inspect(fitted,90,55+150);
        point(fitPoint["document"],181,111);
        assert(fitPoint["contributors"] == hit["contributors"]);
        assert(inspect(fitted,90,100)["state"].str == "padding");
        auto trimmed = call("preview",obj("trim",true,"scale",100,"grayscale",true));
        assert(trimmed["mapping"]["trimOffset"] == obj("x",100,"y",80),trimmed.toString);
        assert(trimmed["pixels"] == J([160,120]));
        auto inner = inspect(trimmed,80,30);
        point(inner["document"],180.5,110.5);
        assert(inner["contributors"] == hit["contributors"]);
        auto custom = call("preview",obj("crop",rect,"pixelWidth",173));
        auto fractional = inspect(custom,87,54);
        import std.math : abs;
        auto at = fractional["document"];
        const ratio = custom["mapping"]["scale"].get!double;
        assert(abs((at[0].get!double-100)*ratio-87.5) < 1e-8 &&
               abs((at[1].get!double-60)*ratio-54.5) < 1e-8);
        assert(fractional["contributors"] == hit["contributors"]);
        // Keep one composite and one isolated map over the same crop.
        auto soloArgs = obj("revision",revision,"crop",rect,"pixelWidth",173,
                            "isolate",obj("kind","path","id",front));
        auto solo = call("preview",soloArgs);
        assert(solo["isolate"] == soloArgs["isolate"] && solo["background"].str == "transparent");
        assert(solo["mapping"]["source"] == custom["mapping"]["source"]);
        auto soloHit = inspect(solo,54,54);
        assert(soloHit["count"].integer == 1 && soloHit["contributors"][0]["id"].integer == front &&
               soloHit["artAlpha"].integer > 120 && soloHit["artAlpha"].integer < 135,soloHit.toString);
        assert(inspect(custom,54,54)["contributors"][0]["id"].integer == back);
        soloArgs["isolate"] = obj("kind","mask","id",3);
        auto maskImage = call("preview",soloArgs);
        assert(inspect(solo,54,54)==soloHit);
        assert(inspect(maskImage,54,54)["state"].str == "transparent" &&
               inspect(maskImage,87,54)["contributors"][0]["id"].integer == gate);
        auto current = call("preview",obj("crop",rect,"pixelWidth",173));
        assert(inspect(custom,87,54)==fractional);
        assert(inspect(maskImage,87,54)["artAlpha"].integer == 255);
        soloArgs["isolate"] = obj("kind","layer","id",2);
        auto rowImage = call("preview",soloArgs);
        assert(inspect(rowImage,54,54)["contributors"][0]["id"].integer == front);
        assert(inspect(solo,54,54,true).str.canFind("out of date"));
        assert(inspect(rowImage,5,5)["state"].str == "transparent");
        foreach (invalid; [obj("kind","path","id",hidden),obj("kind","mask","id",2),
                           obj("kind","layer","id",3),obj("kind","group","id",back)])
            call("preview",obj("revision",revision,"isolate",invalid),true);
        call("preview",obj("isolate",soloArgs["isolate"]),true);
        call("preview",obj("revision",revision,"variants",[2],"isolate",soloArgs["isolate"]),true);
        call("preview",obj("revision",revision-1,"isolate",soloArgs["isolate"]),true);
        assert(inspect(rowImage,54,54)["count"].integer == 1);
        auto filtered = call("check_seam",obj("revision",revision,"ids",[front,back],
            "x",90,"y",110,"axis","horizontal","length",190,"intent","overlap"));
        assert(filtered["assessment"].str == "review" && filtered["paths"][0]["partial"].boolean &&
               filtered["paths"][0]["layerEffects"].boolean,filtered.toString);
        assert(inspect(current,87,54)["contributors"] == hit["contributors"]);
        assert(drawing() == original && call("status") == state && call("capacity") == budget);
        server.finish();
        server = new Server(false,execute,emit);
        edit("visible",obj("id",hidden,"visible",true));
        assert(inspect(current,87,54,true).str.canFind("out of date"));
        assert(inspect(rowImage,54,54,true).str.canFind("out of date"));
        auto revealed = changesSince(maskRef);
        assert(revealed["total"].integer==1 && revealed["findings"][0]["id"].integer==hidden &&
            revealed["findings"][0]["before"]["hidden"].boolean && revealed["protectedChanges"].integer==0 &&
            revealed["pixels"]["changedCells"].integer>0 && revealed["pixels"]["silhouetteCells"].integer==0,revealed.toString);
        auto covered = inspect(call("preview",obj("scale",100)),180,110);
        assert(covered["count"].integer == 2 && covered["contributors"][1]["id"].integer == hidden);
        edit("remove",obj("id",hidden));
        edit("remove",obj("id",gate));
        edit("layer",obj("action","release","layer",3));
        edit("layer",obj("action","remove","layer",3));
        edit("layer",obj("action","clip","layer",2));
        auto clipped = inspect(call("preview",obj("scale",100)),180,110);
        assert(clipped["count"].integer == 2 && clipped["contributors"][0]["clipBase"].integer == 1);
        edit("remove",obj("id",front));
        edit("layer",obj("action","remove","layer",2));
        edit("remove",obj("id",back));
        assert(drawing() == baseline);
        // A four-pixel break, an eight-pixel intentional overlap and a
        // vertical join. A small independent patch covers only part of the gap.
        const west = panel("Left",1,40,60,90,120,100);
        const middleId = panel("Middle",1,94,60,150,120,100);
        const eastPanel = panel("Right",1,142,60,200,120,100);
        const lower = panel("Lower",1,40,120,90,180,100);
        const patchId = panel("Patch",1,90,75,94,89,100);
        edit("group",obj("ids",[west,middleId],"group","Two panels"));
        const seamBefore = drawing();
        auto seamStatus = call("status"), seamHistory = call("capacity");
        server.finish();
        server = new Server(true,execute,emit);
        auto groupView = call("preview",obj("revision",revision,"scale",100,"trim",true,
            "isolate",obj("kind","group","id",middleId)));
        assert(groupView["pixels"] == J([110,60]) && groupView["mapping"]["trimOffset"] == obj("x",40,"y",60));
        assert(inspect(groupView,20,20)["contributors"][0]["id"].integer == west);
        assert(inspect(groupView,60,20)["contributors"][0]["id"].integer == middleId);
        assert(inspect(groupView,51,20)["state"].str == "transparent");
        auto scan = obj("revision",revision,"ids",[west,middleId],"x",30,"y",95,"axis","horizontal",
                        "length",190,"intent","touch");
        auto gap = call("check_seam",scan);
        assert(gap["observed"].str == "gap" && gap["assessment"].str == "mismatch" &&
               gap["interval"] == J([90,94]) && gap["composite"]["empty"].integer == 4,gap.toString);
        auto side = gap["paths"][0];
        assert(side["id"].integer == west && side["group"].str == "Two panels" &&
               side["span"] == J([40,90]) && side["crossings"].array.length == 2,side.toString);
        point(side["bounds"]["upperLeft"],40,60);
        point(side["bounds"]["lowerRight"],90,120);
        auto cross = side["crossings"][0];
        assert(cross["edge"].integer == 1 && abs(cross["point"][0].get!double-90) < 1e-8 &&
               abs(cross["point"][1].get!double-95.5) < 1e-8 && cross.has("incoming") && cross.has("outgoing"));
        scan["y"] = 80;
        auto patched = call("check_seam",scan);
        assert(patched["interval"] == J([90,94]) && patched["composite"]["opaque"].integer == 4);
        scan["ids"] = [eastPanel,middleId];
        scan["intent"] = "overlap";
        auto lap = call("check_seam",scan);
        assert(lap["observed"].str == "overlap" && lap["assessment"].str == "as-expected" &&
               lap["interval"] == J([142,150]) && lap["composite"]["opaque"].integer == 8,lap.toString);
        scan["intent"] = "unknown";
        assert(call("check_seam",scan)["assessment"].str == "review");
        scan["y"] = 230;
        assert(call("check_seam",scan)["observed"].str == "unresolved");
        scan["ids"] = [west,lower];
        scan["axis"] = "vertical";
        scan["x"] = 65;
        scan["y"] = 50;
        scan["intent"] = "touch";
        auto touch = call("check_seam",scan);
        assert(touch["observed"].str == "touch" && touch["interval"] == J([120,120]) &&
               touch["assessment"].str == "as-expected",touch.toString);
        scan["revision"] = revision-1;
        call("check_seam",scan,true);
        scan["revision"] = revision;
        scan["y"] = 999;
        call("check_seam",scan,true);
        scan["ids"] = [west,west];
        call("check_seam",scan,true);
        assert(drawing() == seamBefore && call("status") == seamStatus && call("capacity") == seamHistory);
        server.finish();
        server = new Server(false,execute,emit);
        // The first cubic crosses the same pixel-center line three times.
        // Its two paint runs must not be reduced to a single reported gap.
        const wave = cast(int)edit("create_shape",obj("layer",1,"name","Wave","fill","#1E65BD",
            "nodes",[obj("anchor",[300.0,80.5],"outgoing",[340.0,130.5]),
                     obj("anchor",[420.0,110.5],"incoming",[380.0,60.5]),
                     obj("anchor",[420,180]),obj("anchor",[300,180])]))["id"].integer;
        auto complex = call("check_seam",obj("revision",revision,"ids",[wave,eastPanel],
            "x",120,"y",95,"axis","horizontal","length",340,"intent","touch"));
        auto waveInfo = complex["paths"][0];
        assert(complex["observed"].str == "unresolved" && complex["assessment"].str == "review" &&
               waveInfo["runs"].integer == 2 && waveInfo["crossings"].array.length == 4,complex.toString);
        auto centerHit = waveInfo["crossings"][1];
        assert(centerHit["edge"].integer == 0 && abs(centerHit["t"].get!double-0.5) < 1e-8);
        point(centerHit["outgoing"],340,130.5);
        point(centerHit["incoming"],380,60.5);
        foreach (id; [wave,patchId,lower,eastPanel,middleId,west]) edit("remove",obj("id",id));
        assert(drawing() == baseline);
        server.finish();
        server = new Server(false,execute,emit);
        {
            const testId = panel("Reach",1,40,60,90,120,100);
            auto limbRest = drawing();
            auto old = call("capacity");
            auto region = obj("x",20,"y",40,"width",130,"height",100);
            J limb(string kind, int end)
            {
                return obj("revision",revision,"allowedIds",[testId],"region",region,"scale",200,
                           "mode",kind,"sourceRoot",[40,60],"sourceTip",[90,60],
                           "targetRoot",[40,60],"targetTip",[end,60]);
            }
            auto stale = limb("bend",120);
            stale["revision"] = revision-1;
            reject("propose_limb",stale);
            reject("propose_limb",limb("fit",40));
            auto small = limb("fit",120);
            small["region"] = obj("x",20,"y",40,"width",80,"height",100);
            assert(call("propose_limb",small,true).str.canFind("outside the allowed region"));
            auto offer = limb("bend",120);
            offer["band"] = 80;
            auto proof = call("propose_limb",offer);
            assert(proof["changedIds"] == J([testId]) && reply["result"]["content"].array.length == 3);
            assert(call("review_edit",obj("revision",revision)) == proof);
            auto resolve = obj("revision",revision,"proposalId",proof["proposalId"],"action","discard");
            assert(call("resolve_edit",resolve)["result"].str == "discarded");
            assert(drawing() == limbRest && call("capacity") == old);
            proof = call("propose_limb",limb("fit",120));
            auto png = reply["result"]["content"][2]["data"].str;
            assert(proof["changedPixels"].integer == 1800);
            resolve["action"] = "accept";
            reject("resolve_edit",resolve);
            resolve["proposalId"] = proof["proposalId"];
            edit("resolve_edit",resolve);
            assert(call("capacity")["undo"].integer == old["undo"].integer+1);
            assert(render(obj("crop",region,"scale",200,"background","transparent"),260,200) == png);
            edit("remove",obj("id",testId));
            assert(drawing() == baseline);
        }
        {
            const shapeA = panel("Band",1,100,80,240,170,100);
            const shapeB = panel("Plate",1,270,80,390,170,100);
            auto plain = drawing();
            auto both = [shapeA,shapeB];
            auto finishRef = captureScene([shapeB]);
            edit("lighting",obj("ids",both,"action","shade","material","metal","angle",90,
                                "link",7,"texture",30,"seed",45,"color","#A07842"));
            auto changes = changesSince(finishRef);
            assert(changes["findings"][0]["id"].integer==shapeB && changes["materials"]["metal"].integer==2 &&
                changes["findings"][0]["changes"].array.canFind(J("direction")) &&
                changes["findings"][0]["changes"].array.canFind(J("material")) &&
                changes["pixels"]["changedCells"].integer>0 && changes["pixels"]["silhouetteCells"].integer==0);
            auto one = get(shapeA);
            assert(one["lighting"]["material"].str=="metal" && one["lighting"]["angle"].integer==90 &&
                get(shapeB)["lighting"]==one["lighting"]);
            reject("lighting",obj("ids",[shapeA],"action","linked","link",7,"color","#B0774C"));
            reject("lighting",obj("ids",both,"action","shade","feather",0));
            assert(get(shapeA)==one);
            edit("lighting",obj("ids",both,"action","linked","link",7,"color","#3A7468"));
            assert(get(shapeA)["lighting"]["color"].str=="#3A7468" && get(shapeB)["lighting"]["seed"].integer==45);
            auto gradient = get(shapeB)["gradient"];
            edit("lighting",obj("ids",[shapeB],"action","bake"));
            assert(get(shapeB)["gradient"]==gradient && get(shapeB)["lighting"]==J.init);
            edit("lighting",obj("ids",[shapeA],"action","flat"));
            assert(get(shapeA)["gradient"]==J.init && get(shapeA)["lighting"]==J.init && drawing()!=plain);
            edit("remove",obj("id",shapeA));
            edit("remove",obj("id",shapeB));
            assert(drawing()==baseline);
        }
        {
            auto trackId = cast(int)edit("pencil",obj("color","#286F8E","points",[[200,200],[400,200]]))["ids"][0].integer;
            auto actual = get(trackId);
            reject("parts",obj("ids",[trackId],"action","create","kind","instance","dx",-400));
            assert(get(trackId)==actual);
            auto sleeve = edit("parts",obj("ids",[trackId],"action","create","kind","sleeve","width",60))["ids"];
            assert(sleeve.array.length==2);
            const shellId = cast(int)sleeve[0].integer;
            auto shell = get(shellId);
            assert(shell["component"]["source"].integer==trackId && shell["component"]["kind"].str=="sleeve");
            edit("parts",obj("ids",sleeve,"action","local"));
            edit("move",obj("id",trackId,"dx",0,"dy",60));
            edit("parts",obj("ids",sleeve,"action","refresh"));
            assert(get(shellId)["nodes"]!=shell["nodes"] && get(shellId)["component"]["local"].boolean);
            edit("parts",obj("ids",sleeve,"action","detach"));
            auto detached = get(shellId);
            assert(detached["component"]==J.init);
            reject("parts",obj("ids",sleeve,"action","refresh"));
            edit("move",obj("id",trackId,"dx",0,"dy",40));
            assert(get(shellId)==detached);
            foreach (part; sleeve.array) edit("remove",obj("id",part));
            edit("remove",obj("id",trackId));
            assert(drawing()==baseline);
        }
        // Original wrist test. Extend only the wrist across the four-pixel
        // gap. The cuff and all history must survive every rejected attempt.
        {
            import core.sys.windows.winnt : GENERIC_READ, FILE_SHARE_READ, FILE_SHARE_WRITE, FILE_ATTRIBUTE_NORMAL;
            import std.file : write;
            auto noWrist = captureScene();
            const wrist = panel("Wrist",1,40,60,90,120,100);
            const cuff = panel("Cuff",1,94,60,160,120,100);
            auto expanded = changesSince(noWrist);
            assert(expanded["pixels"]["silhouetteCells"].integer>0 && expanded["total"].integer==2);
            auto keep = get(cuff);
            auto approved = drawing();
            auto priorState = call("status"), history = call("capacity");
            auto wristRegion = obj("x",70,"y",50,"width",50,"height",80);
            auto compare = obj("crop",wristRegion,"scale",200,"background","transparent");
            auto beforeImage = render(compare,100,160);
            auto first = obj("kind","anchor","id",wrist,"node",1,"position",[94,60]);
            auto last = obj("kind","anchor","id",wrist,"node",2,"position",[94,120]);
            J plan(J[] ops, J region)
            {
                return obj("revision",revision,"allowedIds",[wrist],"region",region,"scale",200,"changes",ops);
            }
            auto stale = plan([first,last],wristRegion);
            stale["revision"] = revision-1;
            assert(call("propose_edit",stale,true).str.canFind("revision changed"));
            auto forbidden = obj("kind","move","id",cuff,"dx",1,"dy",0);
            assert(call("propose_edit",plan([first,forbidden],wristRegion),true).str.canFind("outside the allowed IDs"));
            auto narrowRegion = obj("x",90,"y",60,"width",3,"height",60);
            assert(call("propose_edit",plan([first,last],narrowRegion),true).str.canFind("outside the allowed region"));
            reject("propose_edit",plan([obj("kind","move","id",wrist,"dx",1,"node",0)],wristRegion));
            auto noChange = obj("kind","anchor","id",wrist,"node",1,"position",[90,60]);
            reject("propose_edit",plan([noChange],wristRegion));
            reject("review_edit",obj("revision",revision));
            auto offer = plan([first,last],wristRegion);
            auto cuffRef = captureScene([cuff]);
            auto untouchable = plan([forbidden],wristRegion);
            untouchable["reference"] = cuffRef;
            untouchable["allowedIds"] = [cuff];
            assert(call("propose_edit",untouchable,true).str.canFind("Protected"));
            offer["reference"] = cuffRef;
            auto proof = call("propose_edit",offer);
            auto images = reply["result"]["content"].array;
            assert(images.length == 3 && images[1]["mimeType"].str == "image/png" &&
                   images[2]["mimeType"].str == "image/png" && images[1]["data"].str == beforeImage &&
                   images[2]["data"].str != beforeImage && !proof.has("image"));
            auto afterImage = images[2]["data"].str;
            assert(proof["revision"].integer == revision && proof["scale"].integer == 200 &&
                   proof["changedIds"] == J([wrist]) && proof["changedPixels"].integer == 240 &&
                   proof["region"] == wristRegion && proof["changedBounds"] == obj("x",90,"y",60,"width",4,"height",60),
                   proof.toString);
            assert(call("review_edit",obj("revision",revision)) == proof &&
                   reply["result"]["content"][2]["data"].str == afterImage);
            assert(call("propose_edit",offer,true).str.canFind("pending proposal"));
            J resolve(long ticket, string action)
            {
                return obj("revision",revision,"proposalId",ticket,"action",action);
            }
            auto oldId = proof["proposalId"].integer;
            reject("resolve_edit",resolve(oldId+1,"accept"));
            assert(call("resolve_edit",resolve(oldId,"discard"))["result"].str == "discarded");
            reject("resolve_edit",resolve(oldId,"accept"));
            assert(drawing() == approved && call("status") == priorState && call("capacity") == history);
            auto ticket = call("propose_edit",offer)["proposalId"].integer;
            assert(ticket != oldId);
            reject("resolve_edit",resolve(oldId,"accept"));
            auto accept = resolve(ticket,"accept");
            // An external writer won the race. Never replace their bytes.
            write("bridge-test.genart",approved ~ " ");
            assert(call("resolve_edit",accept,true).str.canFind("changed on disk") && drawing() == approved ~ " ");
            write("bridge-test.genart",approved);
            {
                // Refuse replacement while permitting the baseline read.
                auto hold = CreateFileW("bridge-test.genart"w.ptr,GENERIC_READ,FILE_SHARE_READ | FILE_SHARE_WRITE,
                                        null,OPEN_EXISTING,FILE_ATTRIBUTE_NORMAL,null);
                assert(hold != INVALID_HANDLE_VALUE);
                scope(exit) CloseHandle(hold);
                assert(call("resolve_edit",accept,true).str.canFind("could not save"));
            }
            assert(drawing() == approved && call("status") == priorState && call("capacity") == history);
            assert(call("review_edit",obj("revision",revision))["proposalId"].integer == ticket);
            edit("resolve_edit",accept);
            auto corrected = changesSince(cuffRef);
            assert(corrected["protectedChanges"].integer==0 && corrected["total"].integer==1 &&
                corrected["findings"][0]["id"].integer==wrist &&
                corrected["findings"][0]["changes"].array.canFind(J("geometry")));
            assert(get(cuff) == keep && render(compare,100,160) == afterImage && drawing() != approved);
            assert(call("capacity")["undo"].integer == history["undo"].integer+1);
            auto retainedBytes = call("capacity",obj("historyMemory",true))["historyMemory"]["usedBytes"].integer;
            assert(retainedBytes > memory["usedBytes"].integer && retainedBytes <= memory["budgetBytes"].integer);
            reject("resolve_edit",accept);
            reject("review_edit",obj("revision",revision));
            auto shift = obj("kind","move","id",wrist,"dx",1,"dy",0);
            auto wide = obj("x",0,"y",0,"width",1600,"height",1000);
            auto pending = call("propose_edit",plan([shift],wide))["proposalId"].integer;
            edit("move",obj("id",cuff,"dx",3,"dy",0));
            reject("resolve_edit",resolve(pending,"accept"));
            auto conflict = changesSince(cuffRef);
            assert(conflict["protectedChanges"].integer==1 && conflict["findings"][0]["id"].integer==cuff);
            foreach (id; [wrist,cuff]) edit("remove",obj("id",id));
            // Centerlines fit the region. The half-pixel antialiased edge does not.
            auto line = cast(int)edit("create_curve",obj("name","Edge","start",[1100,200],"end",[1180,200],
                "outgoing",[1120,200],"incoming",[1160,200],"stroke","#225599","width",5))["id"].integer;
            auto edge = obj("revision",revision,"allowedIds",[line],
                "region",obj("x",1090,"y",198,"width",100,"height",5),
                "changes",[obj("kind","move","id",line,"dx",0,"dy",1)]);
            assert(call("propose_edit",edge,true).str.canFind("outside the allowed region"));
            edge["region"] = obj("x",1090,"y",197,"width",100,"height",7);
            auto fringe = call("propose_edit",edge);
            assert(fringe["changedBounds"]["y"].integer == 197 &&
                   fringe["changedBounds"]["height"].integer == 7 && fringe["scale"].integer == 100);
            call("resolve_edit",resolve(fringe["proposalId"].integer,"discard"));
            edge["region"] = obj("x",1090,"y",170,"width",100,"height",60);
            edge["scale"] = 400;
            edge["changes"] = [obj("kind","in","id",line,"node",1,"position",[1160,210]),
                               obj("kind","out","id",line,"node",0,"position",[1120,188]),
                               obj("kind","bend","id",line,"edge",0,"t",0.5,"dx",0,"dy",5)];
            auto contour = call("propose_edit",edge);
            assert(contour["pixels"] == J([400,240]) && contour["changedIds"] == J([line]));
            call("resolve_edit",resolve(contour["proposalId"].integer,"discard"));
            edit("remove",obj("id",line));
            assert(drawing() == baseline);
        }
        server.finish();
        server = new Server(false,execute,emit);
    }
    reject("canvas",obj("width",1600,"height",0));
    reject("canvas",obj("width",8193,"height",1100));
    reject("canvas",obj("width",2.5,"height",1000));
    edit("canvas",obj("width",8192,"height",8192));
    assert(call("status")["canvas"] == obj("width",8192,"height",8192));
    render(obj("crop",obj("x",8191,"y",8191,"width",1,"height",1),"scale",100),1,1);
    edit("canvas",obj("width",1,"height",1));
    render(obj(),1,1);
    auto tiny = call("guides");
    foreach (view; tiny["columns"].array) assert(view["crop"].type == Kind.null_);
    edit("canvas",obj("width",1537,"height",911));
    assert(drawing().canFind("GenesisArtStudio 18") && drawing().canFind("canvas 1537 911"));
    assert(call("status")["canvas"] == obj("width",1537,"height",911));
    auto oddGuides = call("guides");
    assert(oddGuides["revision"].integer == revision && oddGuides["columns"][1]["centerX"].get!double == 768.5);
    assert(oddGuides["levels"][0]["y"].get!double == 54.66);
    auto views = oddGuides["columns"];
    assert(views[0]["crop"] == obj("x",0,"y",0,"width",512,"height",911));
    assert(views[1]["crop"] == obj("x",512,"y",0,"width",513,"height",911));
    assert(views[2]["crop"] == obj("x",1025,"y",0,"width",512,"height",911));
    render(obj("crop",views[1]["crop"],"scale",100),513,911);
    render(obj(),769,456);
    auto oddStroke = cast(int)edit("pencil",obj("color","#1053AF","points",[[1,880],[1,910]]))["ids"][0].integer;
    // An actual fractional edit on the odd sheet, independently of its PNG crop.
    server.finish();
    server = new Server(false, execute, emit);
    auto viewRequest = obj("ids",[oddStroke],"columns",3,"from","front","to","side");
    auto wrongSheet = obj("revision",revision,"ids",[oddStroke],"columns",4,"from","front","to","side");
    const sheetBefore = drawing();
    assert(call("copy_view",wrongSheet,true).str.canFind("studio_guides"));
    reject("copy_view",obj("ids",[oddStroke],"columns",3,"from","front","to","front"));
    reject("copy_view",obj("ids",[oddStroke],"columns",3,"from","side","to","back"));
    reject("copy_view",obj("ids",[oddStroke,oddStroke],"columns",3,"from","front","to","side"));
    assert(drawing() == sheetBefore);
    const sentCopy = sends;
    auto viewPairs = edit("copy_view",viewRequest)["copies"].array;
    assert(sends == sentCopy+1 && viewPairs.length == 1 && viewPairs[0]["source"].integer == oddStroke);
    const copiedViewId = cast(int)viewPairs[0]["id"].integer;
    point(get(copiedViewId)["nodes"][0]["anchor"],1+1537.0/3,880);
    edit("move",obj("id",copiedViewId,"dx",10,"dy",0));
    point(get(oddStroke)["nodes"][0]["anchor"],1,880);
    edit("remove",obj("id",copiedViewId));
    assert(drawing() == sheetBefore);
    auto oddCopy = edit("mirror_copy",obj("ids",[oddStroke],"axis","vertical"));
    auto reflectedId = cast(int)oddCopy["copies"][0]["id"].integer;
    point(get(reflectedId)["nodes"][0]["anchor"],1536,880);
    assert(call("sample",obj("x",1536,"y",899))["alpha"].integer > 0);
    render(obj("crop",obj("x",1536,"y",910,"width",1,"height",1),"scale",100),1,1);
    reject("canvas",obj("width",3200,"height",3200));
    // Inspect and align in the same live fixture, using an odd page height
    // so the facial coordinates cannot be rounded to an integer pixel.
    server.finish();
    server = new Server(false, execute, emit);
    const beforeFace = drawing();
    const faceSends = sends;
    const faceSheet = call("guides",obj("face",true));
    assert(sends == faceSends+1 && drawing() == beforeFace &&
           !faceSheet["faceVisible"].boolean && faceSheet["revision"].integer == revision);
    import std.math : abs;
    foreach (i, key; ["eyes","nose","mouth"])
    {
        const feature = faceSheet["face"][key];
        const percent = [50,70,82][i];
        const y = feature["y"].get!double;
        assert(feature["percent"].integer == percent && abs(y-(54.66+911*0.88*percent/750)) < 1e-8);
        auto requestFace = obj("ids",[oddStroke],"guide",key,"position",y);
        auto stale = obj("revision",revision,"ids",[oddStroke],"guide",key,"position",y+1);
        const previous = drawing();
        assert(call("align_guide",stale,true).str.canFind("studio_guides") && previous == drawing());
        edit("align_guide",requestFace);
        assert(abs(get(oddStroke)["nodes"][0]["anchor"][1].get!double-(y-15)) < 1e-8);
        requestFace["revision"] = revision;
        assert(call("align_guide",requestFace)["result"].str == "unchanged");
    }
    assert(!faceSheet.has("eyeCenters"));
    const beforeEyes = sends;
    const eyeSheet = call("guides",obj("eyeCenters",true));
    assert(sends == beforeEyes+1 && eyeSheet["face"] == faceSheet["face"] &&
           eyeSheet["eyeCenters"]["spacingPercent"].integer == 50);
    foreach (right; [false,true])
    {
        const axis = right ? "rightX" : "leftX";
        const guideName = right ? "right-eye" : "left-eye";
        const x = eyeSheet["eyeCenters"][axis].get!double;
        assert(abs(x-(1537.0/6+(right ? 1 : -1)*911.0*0.88/7.5*0.20)) < 1e-8);
        const initialY = get(oddStroke)["nodes"][0]["anchor"][1].get!double;
        const prior = drawing();
        reject("align_guide",obj("ids",[oddStroke],"guide",guideName,"position",x+1));
        assert(prior == drawing());
        edit("align_guide",obj("ids",[oddStroke],"guide",guideName,"position",x));
        const firstPoint = get(oddStroke)["nodes"][0]["anchor"];
        assert(abs(firstPoint[0].get!double-x)<1e-8 && firstPoint[1].get!double == initialY);
    }
    point(get(reflectedId)["nodes"][0]["anchor"],1536,880);
    server.finish();
    server = new Server(false, execute, emit);
    edit("remove",obj("id",oddStroke));
    edit("remove",obj("id",reflectedId));
    auto portrait = edit("canvas",obj("width",1000,"height",1600));
    assert(portrait["canvas"] == call("status")["canvas"]);
    assert(drawing().canFind("GenesisArtStudio 17") && drawing().canFind("canvas 1000 1600"));
    render(obj(),500,800);
    auto edge = cast(int)edit("pencil",obj("color","#1053AF","points",[[900,1300],[960,1500]]))["ids"][0].integer;
    point(get(edge)["nodes"][1]["anchor"],960,1500);
    assert(call("sample",obj("x",930,"y",1400))["alpha"].integer > 0);
    auto savedPortrait = drawing();
    reject("canvas",obj("width",1600,"height",1000));
    reject("pencil",obj("color","#1053AF","points",[[990,1300],[1001,1500]]));
    assert(drawing() == savedPortrait);
    auto resized = edit("resize_canvas",obj("width",1101,"height",1703,"anchor","center"));
    assert(resized["canvas"] == call("status")["canvas"] && resized["anchor"].str == "center");
    assert(!resized["fit"].boolean);
    point(get(edge)["nodes"][1]["anchor"],1010.5,1551.5);
    render(obj(),551,852);
    auto expanded = drawing();
    reject("resize_canvas",obj("width",200,"height",200,"anchor","center"));
    reject("resize_canvas",obj("width",1300,"height",1800,"anchor","around"));
    reject("resize_canvas",obj("width",1300,"height",1800));
    reject("resize_canvas",obj("width",0,"height",1800,"anchor","bottom"));
    assert(drawing() == expanded);
    edit("resize_canvas",obj("width",1000,"height",1600,"anchor","center"));
    assert(drawing() == savedPortrait);
    const clearPng = render(obj("output",obj("width",1137,"height",701)),1137,701);
    const whitePng = render(obj("output",obj("width",1137,"height",701),"background","white"),1137,701);
    assert(clearPng != whitePng);
    assert(clearPng != render(obj("output",obj("width",1137,"height",701),"grayscale",true),1137,701));
    assert(clearPng == render(obj("output",obj("width",1137,"height",701),"grayscale",false),1137,701));
    render(obj("output",obj("width",1137,"height",701),"grayscale",true,"trim",true),1137,701);
    auto region = obj("x",881,"y",1279,"width",91,"height",241);
    assert(render(obj("crop",region,"pixelWidth",91,"grayscale",true),91,241) !=
           render(obj("crop",region,"pixelWidth",91),91,241));
    assert(render(obj("crop",region,"scale",100,"background","transparent"),91,241) !=
           render(obj("crop",region,"scale",100,"background","white"),91,241));
    assert(clearPng != render(obj("output",obj("width",1137,"height",701),"trim",true),1137,701));
    render(obj("crop",obj("x",930,"y",1400,"width",1,"height",1),"scale",100,"trim",true),1,1);
    assert(call("preview",obj("crop",obj("x",0,"y",0,"width",4,"height",4),"trim",true),true)
           .str.canFind("No visible pixels to trim"));
    assert(clearPng == render(obj("output",obj("width",1137,"height",701)),1137,701));
    render(obj("output",obj("width",101,"height",301,"anchor","bottom-left"),"background","white"),101,301);
    render(obj("output",obj("width",1,"height",1)),1,1);
    render(obj(),500,800);
    assert(drawing() == savedPortrait && call("status")["canvas"] == portrait["canvas"]);
    auto beforeFit = sends;
    call("preview",obj("background","white","trim",true),true);
    call("preview",obj("trim","yes"),true);
    call("preview",obj("grayscale",1),true);
    reject("preview",obj("output",obj("width",800,"height",800),"background","none"));
    reject("preview",obj("output",obj("width",0,"height",800)));
    reject("preview",obj("output",obj("width",100,"height",8193)));
    reject("preview",obj("output",obj("width",400,"height",100,"anchor","middle")));
    reject("preview",obj("output",obj("width",400)));
    reject("preview",obj("output",obj("width",100,"height",100,"file","copy.png")));
    reject("preview",obj("output",obj("width",100,"height",100),"scale",100));
    reject("preview",obj("output",obj("width",100,"height",100),
                         "crop",obj("x",0,"y",0,"width",10,"height",20)));
    reject("resize_canvas",obj("width",800,"height",800,"anchor","right","fit","yes"));
    assert(sends == beforeFit && drawing() == savedPortrait);
    auto fitted = edit("resize_canvas",obj("width",800,"height",800,"anchor","right","fit",true));
    assert(fitted["fit"].boolean && fitted["canvas"] == call("status")["canvas"]);
    point(get(edge)["nodes"][1]["anchor"],780,750);
    assert(get(edge)["width"].integer == 8 && call("sample",obj("x",765,"y",700))["alpha"].integer > 0);
    render(obj(),400,400);
    edit("resize_canvas",obj("width",1600,"height",1600,"anchor","center","fit",true));
    edit("resize_canvas",obj("width",1000,"height",1600,"anchor","right","fit",false));
    assert(drawing() == savedPortrait);
    edit("remove",obj("id",edge));
    edit("canvas",obj("width",1600,"height",1000));
    server.finish();
    server = new Server(false, execute, emit);
    auto selected = call("selection");
    assert(selected["primary"].type == Kind.null_ && !selected["ids"].array.length);
    auto before = sends;
    reject("move", obj("id", 1, "dx", 1, "dy", 2, "extra", "invalid"));
    reject("move", obj("id", 1, "dx", double.infinity, "dy", 2));
    reject("rename", obj("id", 1, "name", "x\"\nremove 1"));
    reject("rename", obj("id", 1, "name", "1234567890123456789012345678901234567890123456789"));
    reject("rename", obj("id", 1, "name", "\xed\xa0\x80"));
    reject("point", obj("id", 1, "kind", "anchor", "node", 1, "position", [-1,100]));
    call("width", obj("id", 1, "width", 10), true);
    reject("create_shape", obj("name", "Blank", "nodes", [obj("anchor", [1,2]), obj("anchor", [3,4])]));
    assert(sends == before);

    auto curve = obj("name", "Arc é 線", "start", [120,310], "outgoing", [240,40], "incoming", [600,150],
                     "end", [750,250], "stroke", "#1B1B25", "width", 7, "taper", "start", "strokeOpacity", 25);
    assert(edit("create_curve", curve)["id"].integer == 1);
    curve["revision"] = 100;
    assert(call("create_curve", curve, true).str.canFind("revision changed"));
    auto shape = obj("name", "Loop", "fill", "#80C2E8", "fillOpacity", 65,
        "gradient", obj("mode", "linear", "endColor", "#0102FF", "start", [90,90], "end", [220.5,245]),
        "nodes", [obj("anchor",[50,50]), obj("anchor",[400,60],"outgoing",[605,60]), obj("anchor",[320,420])]);
    // An obsolete ID list must never allocate or send a put. Only a
    // same-revision "invalid" response should fall back to reading rows.
    const beforeIds = sends;
    idsOverride = "ok 100 ids 1 1";
    shape["revision"] = revision;
    assert(call("create_shape",shape,true).str.canFind("revision changed") && sends == beforeIds+2);
    idsOverride = "invalid " ~ revision.to!string;
    assert(edit("create_shape", shape)["id"].integer == 2 && sends == beforeIds+6);
    idsOverride = null;
    const beforeGuide = drawing();
    const sheet = call("guides");
    auto alignRequest = obj("ids",[2,1],"guide","side","position",sheet["columns"][1]["centerX"]);
    reject("align_guide",obj("ids",[1,1],"guide","side","position",800));
    reject("align_guide",obj("ids",[1],"guide","side"));
    reject("align_guide",obj("ids",[1],"guide","other","position",800));
    reject("align_guide",obj("ids",[1],"guide","side","position",-1));
    reject("align_guide",obj("ids",[1,2],"guide","front","position",sheet["columns"][0]["centerX"]));
    auto changedGuide = call("align_guide",obj("revision",revision,"ids",[1,2],"guide","side","position",801),true);
    assert(changedGuide.str.canFind("studio_guides") && drawing() == beforeGuide);
    const sent = sends;
    assert(edit("align_guide",alignRequest)["ids"] == J([2,1]) && sends == sent+1);
    point(get(1)["nodes"][0]["anchor"],520,310);
    point(get(2)["nodes"][0]["anchor"],450,50);
    point(get(2)["gradient"]["start"],490,90);
    alignRequest["revision"] = revision;
    assert(call("align_guide",alignRequest)["result"].str == "unchanged");
    edit("transform_set",obj("ids",[1,2],"dx",-400));
    assert(drawing() == beforeGuide);
    // Keep the remaining geometry checks within the normal client call budget.
    server.finish();
    server = new Server(false, execute, emit);
    auto arc = get(1), loop = get(2);
    assert(arc["name"].str == curve["name"].str && arc["gradient"].type == Kind.null_);
    point(arc["nodes"][0]["outgoing"], 240, 40);
    point(loop["nodes"][0]["incoming"], 50, 50);
    point(loop["nodes"][1]["outgoing"], 605, 60);
    assert(!loop["stroke"]["enabled"].boolean && arc["stroke"]["opacity"].integer == 25);
    assert(loop["fill"]["opacity"].integer == 65 && loop["stroke"]["opacity"].integer == 100);
    assert(drawing.startsWith("GenesisArtStudio 5\n"));
    auto opaque = loop["gradient"]["stops"];
    assert(opaque.array.length == 2 && opaque[1]["color"].str == "#0102FF");
    point(loop["gradient"]["end"], 220.5, 245);

    J radial(int id) { return obj("id", id, "mode", "radial", "start", [175,200], "end", [265,290], "endColor", "#3456CC"); }
    reject("gradient", radial(1));
    reject("gradient", obj("id", 2, "mode", "linear"));
    auto flat = radial(2);
    flat["end"] = flat["start"];
    reject("gradient", flat);
    reject("gradient", obj("id", 2, "mode", "solid", "endColor", "#909090"));
    auto shade = radial(2);
    shade["startColor"] = "#11CCEF";
    edit("gradient", shade);
    auto shaded = get(2);
    assert(shaded["fill"]["color"].str == "#11CCEF" && shaded["fill"]["opacity"].integer == 65);
    assert(shaded["gradient"]["mode"].str == "radial" && shaded["gradient"]["endColor"].str == "#3456CC");
    auto a = obj("position", 0, "color", "#00CCAA", "opacity", 100);
    auto b = obj("position", 45, "color", "#ABCDEF", "opacity", 25);
    auto c = obj("position", 100, "color", "#FFAAAA", "opacity", 0);
    auto stops = [a,b,c];
    foreach (bad; [[a],[b,c],[a,b,c,c],[a,b],[a,obj("position",25,"color","#ABCDEF","opacity",101),c],
                   [a,obj("position",2.5,"color","#ABCDEF","opacity",10),c]])
        reject("stops", obj("id", 2, "stops", bad));
    reject("stops", obj("id", 1, "stops", stops));
    auto mismatch = radial(2);
    mismatch["stops"] = stops;
    reject("gradient", mismatch);
    J[] fullRamp = [a];
    foreach (p; 1 .. 7) fullRamp ~= obj("position",p*13,"color","#ABCDEF","opacity",50);
    fullRamp ~= c;
    edit("stops",obj("id",2,"stops",fullRamp));
    const atCapacity = drawing();
    auto withStops = call("capacity",obj("historyMemory",true,"gradients",true));
    assert(withStops.has("historyMemory") && withStops["gradients"] ==
           obj("mostStops",8,"stopLimit",8,"atLimit",1,"firstAtLimit",2) &&
           withStops["revision"].integer == revision && drawing() == atCapacity);
    edit("stops", obj("id", 2, "stops", stops));
    assert(call("capacity",obj("gradients",true))["gradients"] ==
           obj("mostStops",3,"stopLimit",8,"atLimit",0,"firstAtLimit",J.init));
    auto layered = get(2);
    assert(layered["fill"]["color"].str == "#00CCAA" && layered["fill"]["opacity"].integer == 65);
    assert(layered["gradient"]["stops"] == J(stops) && layered["gradient"]["endColor"].str == "#FFAAAA");
    assert(drawing.startsWith("GenesisArtStudio 6\n"));
    const rampBefore = drawing();
    auto currentSelection = call("selection");
    const startSearch = sends;
    call("find_color",obj("channel","both","color","#ABCDEF"),true);
    call("find_color",obj("channel","fill","color","#ABCD"),true);
    call("find_color",obj("channel","fill","color","#ABCDEF","revision",revision),true);
    assert(sends == startSearch);
    auto matches = call("find_color",obj("channel","fill","color","#abCDef"));
    assert(matches["revision"].integer == revision && matches["ids"] == J([2]) && sends == startSearch+1);
    assert(call("find_color",obj("channel","stroke","color","#ABCDEF"))["ids"].array.length == 0);
    assert(call("find_color",obj("channel","fill","color","#FFAAAA"))["ids"] == J([2]));
    assert(currentSelection == call("selection") && drawing() == rampBefore);
    reject("reverse_gradients",obj("ids",[2,2]));
    reject("reverse_gradients",obj("ids",[2,1]));
    reject("reverse_gradients",obj("ids",[2],"revision",1));
    assert(drawing() == rampBefore);
    const sentRamp = sends;
    assert(edit("reverse_gradients",obj("ids",[2]))["ids"] == J([2]) && sends == sentRamp+1);
    auto reversedFill = get(2);
    assert(reversedFill["fill"]["opacity"].integer == 65 && reversedFill["fill"]["color"].str == "#FFAAAA" &&
           reversedFill["gradient"]["stops"][1]["position"].integer == 55 &&
           reversedFill["gradient"]["stops"][0]["opacity"].integer == 0 &&
           reversedFill["gradient"]["start"] == layered["gradient"]["start"] &&
           reversedFill["gradient"]["end"] == layered["gradient"]["end"]);
    edit("reverse_gradients",obj("ids",[2]));
    assert(drawing() == rampBefore);
    // Test a separate client using a source and a fresh destination.
    server.finish();
    server = new Server(false, execute, emit);
    auto destShape = obj("name","Light","fill","#112233","fillOpacity",34,
        "gradient",obj("mode","linear","start",[12,48],"end",[240,90],"endColor","#998877"),
        "nodes",[obj("anchor",[50,50]),obj("anchor",[200,50]),obj("anchor",[200,100])]);
    const destId = cast(int)edit("create_shape",destShape)["id"].integer;
    reject("match_stops",obj("source",2,"ids",[2,destId]));
    reject("match_stops",obj("source",2,"ids",[destId,1]));
    reject("match_stops",obj("source",2,"ids",[destId,destId]));
    const countBefore = sends;
    auto matched = edit("match_stops",obj("source",2,"ids",[destId]));
    assert(sends == countBefore+1 && matched["source"].integer == 2 && matched["ids"] == J([destId]));
    auto destination = get(destId);
    assert(destination["gradient"]["stops"] == J(stops) && destination["fill"]["opacity"].integer == 34 &&
           destination["gradient"]["mode"].str == "linear" && get(2) == layered);
    point(destination["gradient"]["start"],12,48);
    point(destination["gradient"]["end"],240,90);
    auto axisRequest = obj("ids",[destId,2],"start",[-24.5,100.0],"end",[415,250]);
    reject("gradient_axis",obj("ids",[2,1],"start",[0,0],"end",[50,70]));
    reject("gradient_axis",obj("ids",[2],"start",[0,0],"end",[0,0]));
    reject("gradient_axis",obj("ids",[2],"start",[-100001,0],"end",[1,0]));
    const beforeAxis = sends;
    assert(edit("gradient_axis",axisRequest)["ids"] == J([destId,2]) && sends == beforeAxis+1);
    auto axisLight = get(destId)["gradient"], axisShade = get(2)["gradient"];
    assert(axisLight["mode"].str == "linear" && axisShade["mode"].str == "radial" &&
           axisLight["stops"] == J(stops) && axisShade["stops"] == J(stops));
    point(axisLight["start"],-24.5,100);
    point(axisShade["end"],415,250);
    // Keep this group within the normal per-session call limit.
    server.finish();
    server = new Server(false, execute, emit);
    const beforeHue = drawing();
    reject("shift_hue",obj("ids",[2,destId],"direction","positive","degrees",181,"channel","both"));
    reject("shift_hue",obj("ids",[2,2],"direction","negative","degrees",120,"channel","fill"));
    reject("shift_hue",obj("ids",[2,999999],"direction","positive","degrees",180,"channel","both"));
    reject("shift_hue",obj("ids",[2],"direction","negative","degrees",15,"channel","fill","revision",1));
    reject("shift_hue",obj("ids",[1],"direction","negative","degrees",65,"channel","fill"));
    assert(beforeHue == drawing());
    const hueStart = sends;
    auto rotated = edit("shift_hue",obj("ids",[destId,2],"direction","positive","degrees",120,"channel","fill"));
    assert(sends == hueStart+1 && rotated["ids"] == J([destId,2]));
    foreach (which; [2,destId])
    {
        auto changed = get(which);
        auto detail = changed["gradient"];
        assert(changed["fill"]["color"].str == "#AA00CC" && detail["endColor"].str == "#AAFFAA" &&
               detail["stops"][1]["color"].str == "#EFABCD" && detail["stops"][1]["opacity"].integer == 25 &&
               detail["stops"][1]["position"].integer == 45 && detail["end"] == axisShade["end"]);
    }
    edit("shift_hue",obj("ids",[2,destId],"direction","negative","degrees",120,"channel","fill"));
    assert(beforeHue == drawing());
    server.finish();
    server = new Server(false, execute, emit);
    const beforeTone = drawing();
    reject("adjust_tone",obj("ids",[2,destId],"mode","lighten","percent",0,"channel","both"));
    reject("adjust_tone",obj("ids",[2,2],"mode","darken","percent",60,"channel","fill"));
    reject("adjust_tone",obj("ids",[2,999999],"mode","lighten","percent",100,"channel","both"));
    reject("adjust_tone",obj("ids",[2],"mode","darken","percent",50,"channel","fill","revision",1));
    reject("adjust_tone",obj("ids",[1],"mode","darken","percent",30,"channel","fill"));
    assert(drawing() == beforeTone);
    const sentTone = sends;
    auto toned = edit("adjust_tone",obj("ids",[2,destId],"mode","darken","percent",50,"channel","fill"));
    assert(toned["ids"] == J([2,destId]) && sends == sentTone+1);
    foreach (which; [2,destId])
    {
        auto updated = get(which);
        auto detail = updated["gradient"];
        assert(updated["fill"]["color"].str == "#006655" && detail["endColor"].str == "#805555" &&
               detail["stops"][1]["color"].str == "#566778" && detail["stops"][1]["opacity"].integer == 25 &&
               detail["stops"][1]["position"].integer == 45 && detail["end"] == axisShade["end"]);
    }
    auto recolor = obj("ids",[destId,2],"channel","fill","source","#566778","target","#ff00AB");
    const initialData = drawing();
    auto badColor = obj("revision",revision,"ids",[2,1],"channel","fill","source","#566778","target","#000000");
    assert(call("replace_color",badColor,true).str.canFind("studio_find_color"));
    reject("replace_color",obj("ids",[2],"channel","stroke","source","#566778","target","#000000"));
    reject("replace_color",obj("ids",[2,2],"channel","fill","source","#566778","target","#000000"));
    reject("replace_color",obj("ids",[2],"channel","fill","source","#ABC","target","#000000"));
    reject("replace_color",obj("ids",[2],"channel","both","source","#566778","target","#000000"));
    reject("replace_color",obj("ids",[2],"channel","fill","source","#566778","target","#566778"));
    reject("replace_color",obj("ids",[2],"channel","fill","source","#566778","target","#000000","revision",1));
    assert(drawing() == initialData);
    const sentReplacement = sends;
    auto recolored = edit("replace_color",recolor);
    assert(recolored["ids"] == J([destId,2]) && sends == sentReplacement+1);
    assert(call("find_color",obj("channel","fill","color","#FF00AB"))["ids"].array.length == 2);
    foreach (which; [2,destId])
    {
        auto updatedStops = get(which)["gradient"]["stops"];
        assert(updatedStops[0]["color"].str == "#006655" && updatedStops[2]["color"].str == "#805555" &&
               updatedStops[1] == obj("position",45,"color","#FF00AB","opacity",25));
    }
    edit("stops",obj("id",2,"stops",stops));
    edit("gradient_axis",obj("ids",[2],"start",[175,200],"end",[265,290]));
    edit("remove",obj("id",destId));
    assert(drawing() == rampBefore);
    auto linear = radial(2);
    linear["mode"] = "linear";
    linear["endColor"] = "#FFAAAA";
    edit("gradient", linear);
    assert(get(2)["gradient"]["stops"] == J(stops));
    edit("gradient", obj("id",2,"mode","radial","start",[175,200],"end",[265,290],"stops",stops));
    assert(get(2) == layered);
    edit("stops", obj("id", 2, "stops", opaque));
    assert(drawing.startsWith("GenesisArtStudio 5\n"));
    edit("gradient", obj("id", 2, "mode", "solid"));
    assert(get(2)["gradient"].type == Kind.null_ && drawing.startsWith("GenesisArtStudio 4\n"));

    foreach (value; [101.0,3.5]) reject("opacity", obj("id",1,"channel","stroke","percent",value));
    reject("opacity", obj("id",1,"channel","fill","percent",50));
    edit("opacity", obj("id",1,"channel","stroke","percent",0));
    assert(get(1)["stroke"]["opacity"].integer == 0);
    edit("opacity", obj("id",1,"channel","stroke","percent",100));
    edit("opacity", obj("id",2,"channel","fill","percent",100));
    assert(call("objects", obj("query","é arc"))["matches"][0]["id"].integer == 1);
    auto page = call("objects", obj("limit",1));
    assert(page["matches"][0]["index"].integer == 1 && page["nextOffset"].integer == 1);
    assert(call("objects", obj("offset",1))["matches"][0]["id"].integer == 1);
    edit("move", obj("id",1,"dx",4.25,"dy",6));
    edit("point", obj("id",2,"node",1,"kind","anchor","position",[401.25,55]));
    edit("point", obj("id",1,"node",1,"kind","in","position",[500,101]));
    edit("paint", obj("id",2,"channel","fill","color","#0099FF","enabled",true));
    foreach (badWidth; [0.0, 0.1, 1.25, 96.5]) reject("width",obj("id",1,"width",badWidth));
    edit("width",obj("id",1,"width",0.5));
    assert(get(1)["width"].get!double == 0.5 && drawing().startsWith("GenesisArtStudio 19"));
    edit("width", obj("id",1,"width",9));
    edit("taper", obj("id",1,"taper","both"));
    edit("rename", obj("id",2,"name","Blue \\ sky"));
    edit("visible", obj("id",2,"visible",false));
    assert(call("visible", obj("revision",revision,"id",2,"visible",false))["result"].str == "unchanged");
    edit("order", obj("id",2,"index",0));
    auto hidden = get(2), shifted = get(1);
    assert(hidden["name"].str == "Blue \\ sky" && !hidden["visible"].boolean && !hidden["locked"].boolean);
    assert(hidden["fill"]["color"].str == "#0099FF");
    point(hidden["nodes"][1]["outgoing"], 606.25, 55);
    point(shifted["nodes"][0]["anchor"], 124.25, 316);
    point(shifted["nodes"][1]["incoming"], 500, 101);
    assert(shifted["width"].integer == 9 && shifted["taper"].str == "both");
    assert(call("objects", obj("query","#2"))["matches"][0]["index"].integer == 0);
    render(obj(), 800, 500);
    render(obj("scale",100,"background","transparent"), 1600, 1000);
    render(obj("scale",100,"trim",true),1600,1000);
    render(obj("crop",obj("x",100,"y",160,"width",240,"height",150),"scale",400), 960, 600);
    // The full page is 1600 x 1000. A square detail can be taller than it at 2x.
    render(obj("crop",obj("x",417,"y",185,"width",640,"height",640),
               "scale",200,"background","transparent"),1280,1280);
    render(obj("crop",obj("x",0,"y",0,"width",800,"height",4),"scale",400),3200,16);
    render(obj("crop",obj("x",0,"y",0,"width",1600,"height",4),"scale",400),6400,16);
    auto exact = obj("x",37,"y",13,"width",91,"height",61);
    render(obj("crop",exact,"pixelWidth",137,"background","transparent"),137,92);
    render(obj("crop",exact,"pixelHeight",101,"background","white"),151,101);
    call("preview",obj("crop",exact,"pixelHeight",8192),true);
    call("preview",obj("crop",exact,"pixelWidth",100,"pixelHeight",100),true);
    call("preview",obj("crop",exact,"pixelWidth",100,"scale",100),true);
    call("preview",obj("output",obj("width",100,"height",100),"pixelHeight",100),true);
    render(obj("output",obj("width",8192,"height",8)),8192,8);
    call("preview", obj("scale",72), true);
    call("preview", obj("crop",obj("x",1560,"y",0,"width",50,"height",80)), true);

    auto disk = drawing();
    assert(disk.startsWith("GenesisArtStudio 2\n") && disk.canFind("state hidden editable"));
    reject("move", obj("id",1,"dx",-2000,"dy",0));
    reject("remove", obj("revision",1,"id",1));
    assert(drawing == disk);
    reject("transform", obj("id",2,"scaleX",0,"scaleY",1,"degrees",90));
    edit("transform", obj("id",1,"scaleX",-1,"scaleY",1,"degrees",0,"pivot",[600,400]));
    auto reflected = get(1);
    point(reflected["nodes"][0]["anchor"], 1075.75, 316);
    point(reflected["nodes"][1]["incoming"], 700, 101);
    reject("node", obj("id",2,"node",2,"operation","split"));
    reject("node", obj("id",2,"node",2,"operation","split","t",1));
    reject("node", obj("id",2,"node",2,"operation","corner","t",0.5));
    edit("node", obj("id",2,"node",2,"operation","split","t",0.5));
    auto divided = get(2);
    assert(divided["nodes"].array.length == 4);
    point(divided["nodes"][3]["anchor"], 185, 235);
    edit("node", obj("id",2,"node",3,"operation","remove"));
    assert(get(2)["nodes"].array.length == 3);
    foreach (operation; ["smooth","corner","straighten"])
        edit("node", obj("id",2,"node",1,"operation",operation));
    edit("point", obj("id",2,"node",0,"kind","in","position",[60,75],"coupling","mirror"));
    point(get(2)["nodes"][0]["outgoing"], 40, 25);
    reject("point", obj("id",2,"node",0,"kind","anchor","position",[10,10],"coupling","link"));
    reject("transform_set", obj("ids",[1,1],"dx",4));
    reject("transform_set", obj("ids",cast(int[])null,"dx",4));
    reject("transform_set", obj("ids",[1,2],"dx",-51));
    auto moved = edit("transform_set", obj("ids",[2,1],"dx",40,"dy",45));
    assert(moved["ids"] == J([2,1]));
    point(get(2)["nodes"][0]["anchor"], 90, 95);
    point(get(1)["nodes"][0]["anchor"], 1115.75, 361);
    edit("transform_set", obj("ids",[2,1],"pivot",[800,500],"degrees",180));
    point(get(2)["nodes"][0]["anchor"], 1510, 905);
    reject("group", obj("ids",[1,1],"group","Both"));
    reject("group", obj("ids",[1],"group","invalid \""));
    auto grouped = edit("group", obj("ids",[1,2],"group","Éclat & light"));
    assert(grouped["group"].str == "Éclat & light" && get(2)["group"] == grouped["group"]);
    auto found = call("objects", obj("query","éclat"));
    assert(found["total"].integer == 2);
    foreach (item; found["matches"].array) assert(item["group"] == grouped["group"]);
    edit("group", obj("ids",[2,1],"group",""));
    assert(get(1)["group"].type == Kind.null_);
    edit("remove", obj("id",2));
    assert(call("status")["objects"].integer == 1 && drawing.startsWith("GenesisArtStudio 1\n"));
    auto added = edit("create_shape", obj("name","Glow",
        "nodes",[obj("anchor",[60,30]), obj("anchor",[400,60]), obj("anchor",[210,230])],
        "gradient",obj("mode","linear","start",[70,50],"end",[218,65],"stops",stops)));
    assert(added["id"].integer == 2);
    auto glow = get(2);
    assert(glow["gradient"]["stops"] == J(stops) && glow["fill"]["color"] == a["color"]);
    render(obj("scale",100,"background","transparent"), 1600, 1000);

    // A fresh client tests the library on the same saved drawing.
    server.finish();
    server = new Server(false, execute, emit);
    auto lagoon = call("palette", obj("palette","lagoon"));
    assert(lagoon["revision"].integer == revision && lagoon["colors"][0]["color"].str == "#100E29");
    assert(lagoon["gradients"][3]["stops"].array.length == 6);
    assert(lagoon["gradients"][5]["stops"].array[$-1] == obj("position",100,"color","#78C8FF","opacity",85));
    foreach (palette; ["studio","ember","personal"])
    {
        auto other = call("palette", obj("palette",palette));
        assert(other["colors"].array.length == 16 && other["gradients"].array.length == 6);
    }
    call("palette", obj("palette","file"), true);
    J preset(int slot, string target = "gradient", int id = 2)
    {
        return obj("id",id,"target",target,"palette","lagoon","slot",slot);
    }
    reject("preset", preset(4,"gradient",1));
    reject("preset", preset(0));
    reject("preset", preset(7));
    reject("preset", preset(4,"store"));
    auto stale = preset(4);
    stale["revision"] = 1;
    reject("preset", stale);
    edit("preset", preset(4));
    auto prism = get(2)["gradient"];
    assert(prism["stops"] == lagoon["gradients"][3]["stops"]);
    assert(prism["start"] == glow["gradient"]["start"] && prism["end"] == glow["gradient"]["end"]);
    auto same = preset(4);
    same["revision"] = revision;
    assert(call("preset", same)["result"].str == "unchanged");
    edit("preset", preset(6));
    auto reflection = get(2)["gradient"];
    assert(reflection["mode"].str == "radial" && reflection["stops"] == lagoon["gradients"][5]["stops"]);
    edit("preset", preset(1,"fill"));
    assert(get(2)["fill"]["color"].str == "#100E29");
    edit("preset", preset(8,"stroke",1));
    assert(get(1)["stroke"]["color"] == lagoon["colors"][7]["color"]);
    auto empty = call("sample", obj("x",1599,"y",999));
    assert(empty["color"].type == Kind.null_ && empty["alpha"].integer == 0);
    auto white = call("sample", obj("x",1599,"y",999,"background","white"));
    assert(white["color"].str == "#FFFFFF" && white["alpha"].integer == 255);
    auto source = call("sample", obj("x",200,"y",120));
    assert(source["revision"].integer == revision && source["alpha"].integer > 0);
    auto original = drawing();
    call("sample", obj("x",1600,"y",0), true);
    call("sample", obj("x",0,"y",1.5), true);
    call("sample", obj("x",0,"y",0,"background","screen"), true);
    reject("pick", obj("id",1,"target","stroke","x",1599,"y",999));
    reject("pick", obj("id",1,"target","fill","x",200,"y",120));
    reject("pick", obj("id",2,"target","stop","x",200,"y",120));
    reject("pick", obj("id",2,"target","stroke","x",200,"y",120,"slot",2));
    reject("pick", obj("id",2,"target","stop","x",200,"y",120,"slot",8));
    reject("pick", obj("id",2,"target","stop","x",200,"y",120,"slot",1,"revision",1));
    assert(drawing() == original);
    edit("pick", obj("id",1,"target","stroke","x",200,"y",120));
    assert(get(1)["stroke"]["color"] == source["color"]);
    auto previous = get(2)["gradient"]["stops"][1];
    edit("pick", obj("id",2,"target","stop","slot",2,"x",1599,"y",999,"background","white"));
    auto changed = get(2)["gradient"]["stops"][1];
    assert(changed["color"].str == "#FFFFFF" && changed["opacity"] == previous["opacity"]);
    edit("pick", obj("id",2,"target","fill","x",1599,"y",999,"background","white"));
    assert(get(2)["fill"]["color"].str == "#FFFFFF");
    auto beforeMirror = drawing();
    reject("mirror_copy", obj("ids",[1,1],"axis","vertical"));
    reject("mirror_copy", obj("ids",[1],"axis","diagonal"));
    reject("mirror_copy", obj("ids",[2],"axis","horizontal","position",1001));
    reject("mirror_copy", obj("ids",[2],"axis","vertical","position",0));
    reject("mirror_copy", obj("ids",[2],"axis","vertical","revision",1));
    assert(drawing() == beforeMirror);
    auto mirrored = edit("mirror_copy", obj("ids",[2,1],"axis","vertical"));
    auto pairs = mirrored["copies"].array;
    assert(pairs.length == 2 && pairs[0]["source"].integer == 1 && pairs[1]["source"].integer == 2);
    const newShape = cast(int)pairs[1]["id"].integer;
    point(get(newShape)["nodes"][0]["anchor"],1540,30);
    assert(get(newShape)["gradient"]["stops"] == get(2)["gradient"]["stops"]);
    auto otherSide = edit("mirror_copy", obj("ids",[2],"axis","horizontal","position",300));
    point(get(cast(int)otherSide["copies"][0]["id"].integer)["nodes"][0]["anchor"],60,570);
    // Exercise a new client on the same saved drawing for the Pencil suite.
    // Keep each suite below the per-client call limit even on fast machines.
    server.finish();
    server = new Server(false, execute, emit);
    assert(call("status")["revision"].integer == revision);
    auto beforePencil = drawing();
    reject("pencil", obj("points",[[1,2]],"color","#1030AF"));
    reject("pencil", obj("points",[[1,2],[4,1001]],"color","#1030AF"));
    reject("pencil", obj("points",[[1,2],[1,2]],"color","#1030AF"));
    reject("pencil", obj("points",[[1,2],[4,5]],"color","#FF","taper","start"));
    reject("pencil", obj("points",[[1,2],[4,5]],"color","#1030AF","width",0));
    reject("pencil", obj("points",[[1,2],[4,5]],"color","#1030AF","revision",1));
    assert(drawing() == beforePencil);
    auto line = edit("pencil", obj("points",[[20,30],[160,90]],"color","#1030AF"));
    assert(line["ids"].array.length == 1);
    auto firstPencil = get(cast(int)line["ids"][0].integer);
    assert(firstPencil["stroke"]["color"].str == "#1030AF" && firstPencil["width"].integer == 16 &&
           firstPencil["taper"].str == "both" && firstPencil["group"].type == Kind.null_);
    auto rightAngle = edit("pencil", obj("points",[[10,20],[80,20],[80,60]],"color","#112233",
        "mode","fine","opacity",55,"width",7,"taper","end"));
    assert(rightAngle["ids"].array.length == 2);
    auto pieceA = get(cast(int)rightAngle["ids"][0].integer);
    auto pieceB = get(cast(int)rightAngle["ids"][1].integer);
    assert(pieceA["group"].str.length && pieceA["group"] == pieceB["group"] &&
           pieceA["taper"].str == "even" && pieceB["taper"].str == "end" &&
           pieceB["stroke"]["opacity"].integer == 55 && pieceA["width"].integer == 7);
    point(pieceA["nodes"][1]["anchor"],80,20);
    point(pieceB["nodes"][0]["anchor"],80,20);
    assert(pieceA["coat"].integer > 0 && pieceA["coat"] == pieceB["coat"] &&
           firstPencil["coat"].type == Kind.null_ && drawing.startsWith("GenesisArtStudio 7\n"));
    auto ids = rightAngle["ids"];
    auto single = call("sample", obj("x",80,"y",20))["alpha"].integer;
    assert(single >= 139 && single <= 141);
    auto recorded = drawing();
    reject("coat", obj("ids",ids,"mode","bad"));
    reject("coat", obj("ids",ids,"mode","separate","revision",1));
    reject("coat", obj("ids",[1,1],"mode","shared"));
    reject("coat", obj("ids",line["ids"],"mode","shared"));
    reject("coat", obj("ids",[2],"mode","separate"));
    assert(recorded == drawing());
    edit("coat",obj("ids",ids,"mode","separate"));
    assert(get(cast(int)ids[0].integer)["coat"].type == Kind.null_ &&
           !drawing.startsWith("GenesisArtStudio 7\n"));
    auto layeredAlpha = call("sample", obj("x",80,"y",20))["alpha"].integer;
    assert(layeredAlpha >= 202 && layeredAlpha <= 205);
    edit("coat",obj("ids",ids,"mode","shared"));
    assert(call("sample", obj("x",80,"y",20))["alpha"].integer == single &&
           get(cast(int)ids[1].integer)["group"] == pieceB["group"]);
    J jitter = obj("points",[[10,100],[14,103],[18,97],[22,103],[26,97],[30,103],[34,97],[38,103],[42,100]],
                   "color","#1675AE","mode","fine","taper","even","stabilizer","invalid");
    auto beforeSteady = drawing();
    reject("pencil",jitter);
    assert(drawing() == beforeSteady);
    jitter["stabilizer"] = "off";
    auto direct = edit("pencil",jitter)["ids"].array;
    assert(direct.length == 8);
    foreach (level; ["low","high"])
    {
        jitter["stabilizer"] = level;
        auto filtered = edit("pencil",jitter)["ids"].array;
        assert(filtered.length && filtered.length < direct.length);
        point(get(cast(int)filtered[0].integer)["nodes"][0]["anchor"],10,100);
        point(get(cast(int)filtered[$-1].integer)["nodes"][1]["anchor"],42,100);
    }
    auto target = cast(int)edit("pencil",obj("points",[[100,900],[500,900]],"color","#1030AF"))["ids"][0].integer;
    auto untouched = cast(int)edit("pencil",obj("points",[[100,900],[500,900]],"color","#FFFFFF"))["ids"][0].integer;
    auto beforeErase = drawing();
    reject("erase",obj("ids",[target,target],"diameter",20,"points",[[300,900]]));
    reject("erase",obj("ids",[target,newShape],"diameter",20,"points",[[300,900]]));
    reject("erase",obj("ids",[target],"diameter",97,"points",[[300,900]]));
    reject("erase",obj("ids",[target],"diameter",20,"points",[[300,1001]]));
    assert(call("erase",obj("revision",revision,"ids",[target],"diameter",20,
        "points",[[300,30]]))["result"].str == "unchanged" && drawing() == beforeErase);
    auto fragments = edit("erase",obj("ids",[target],"diameter",20,"points",[[300,800],[300,980]]))["ids"].array;
    assert(fragments.length == 2 && fragments[0].integer == target && drawing.startsWith("GenesisArtStudio 8\n"));
    auto otherFragment = cast(int)fragments[1].integer;
    assert(get(target)["taperRange"][1].get!double < 0.5 && get(otherFragment)["taperRange"][0].get!double > 0.5);
    point(get(untouched)["taperRange"],0,1);
    assert(edit("erase",obj("ids",[untouched],"diameter",40,"points",[[80,900],[520,900]]))["ids"].array.length == 0);
    assert(call("sample",obj("x",300,"y",900))["alpha"].integer == 0);
    auto pressureArgs = obj("points",[[100,800],[300,800],[500,800]],"width",50,"taper","even",
        "color","#345CBB","pressure",[10,100,30],"stabilizer","low");
    auto weighted = cast(int)edit("pencil",pressureArgs)["ids"][0].integer;
    auto profile = get(weighted);
    assert(profile["pressure"].array.length == 9 && profile["pressure"][0].integer == 10 &&
           profile["pressure"][4].integer == 100 && profile["pressure"][8].integer == 30);
    point(profile["pressureRange"],0,1);
    assert(drawing.startsWith("GenesisArtStudio 9\n"));
    auto kept = drawing();
    pressureArgs["pressure"] = [5,10];
    reject("pencil",pressureArgs);
    auto levels = [100,90,70,30,10,30,70,90,100];
    reject("pressure",obj("id",newShape,"levels",levels));
    reject("pressure",obj("id",weighted,"levels",[1,2,3]));
    reject("pressure",obj("id",weighted,"levels",[0,10,20,30,40,50,60,70,80]));
    assert(drawing() == kept);
    assert(call("sample",obj("x",300,"y",815))["alpha"].integer == 255);
    edit("pressure",obj("id",weighted,"levels",levels));
    assert(get(weighted)["pressure"] == J(levels) && call("sample",obj("x",300,"y",815))["alpha"].integer == 0);
    auto book = call("brushes");
    auto brushes = book["brushes"].array;
    assert(book["revision"].integer == revision && brushes.length == 6 &&
        brushes[2]["slot"].integer == 3 && brushes[2]["color"].str == "#315EC4" &&
        brushes[2]["pressure"][4].integer == 100 && brushes[2]["stabilizer"].str == "high");
    auto originalBookDrawing = drawing();
    reject("brush_stroke",obj("slot",7,"points",[[10,60],[400,60]]));
    reject("brush_stroke",obj("slot",1,"points",[[10,60],[400,60]],"pressure",[20,80,40]));
    reject("brush_stroke",obj("slot",1,"points",[[10,60],[400,60]],"width",22));
    reject("apply_brush",obj("slot",1,"id",newShape));
    assert(drawing() == originalBookDrawing);
    auto ink = edit("brush_stroke",obj("slot",3,"points",[[100,700],[500,700]],"pressure",[50,50]));
    assert(ink["ids"].array.length == 1);
    auto brushId = cast(int)ink["ids"][0].integer;
    auto drawn = get(brushId);
    assert(drawn["width"].integer == 36 && drawn["pressure"][4].integer == 50 &&
        drawn["stroke"]["color"].str == "#315EC4");
    assert(brushes[2]["dynamics"]["response"].integer == 50);
    reject("dynamics",obj("id",brushId,"stops",[10,10,90]));
    reject("dynamics",obj("id",brushId,"entry",22,"reset",true));
    assert(get(brushId) == drawn);
    edit("dynamics",obj("id",brushId,"levels",[20,50,95,60,30],"stops",[10,65,90],"entry",22,"exit",15,
                        "response",78,"floor",10,"variation",20,"seed",42));
    auto tunedStroke = get(brushId);
    assert(tunedStroke["pressure"] == drawn["pressure"] && tunedStroke["nodes"] == drawn["nodes"] &&
           tunedStroke["dynamics"]["stops"][1].integer == 65 && tunedStroke["dynamics"]["seed"].integer == 42);
    edit("dynamics",obj("id",brushId,"seed",9));
    assert(get(brushId)["dynamics"]["entry"].integer == 22);
    edit("dynamics",obj("id",brushId,"reset",true));
    assert(get(brushId) == drawn);
    edit("apply_brush",obj("slot",4,"id",brushId));
    auto restyled = get(brushId);
    assert(restyled["nodes"] == drawn["nodes"] && restyled["stroke"]["opacity"].integer == 68 &&
        restyled["pressure"] == brushes[3]["pressure"] && call("brushes")["brushes"] == book["brushes"]);
    auto beforeSymmetry = drawing();
    reject("brush_stroke",obj("slot",3,"points",[[90,165],[500,190]],"position",500));
    reject("brush_stroke",obj("slot",3,"points",[[90,165],[500,190]],"symmetry","horizontal","position",1001));
    reject("pencil",obj("points",[[90,165],[500,190]],"color","#1030AF","symmetry","diagonal"));
    reject("pencil",obj("points",[[90,165],[500,190]],"color","#1030AF","symmetry","vertical","position",100));
    assert(drawing() == beforeSymmetry);
    auto twins = edit("brush_stroke",obj("slot",3,"points",[[130,550],[430,590]],
        "symmetry","horizontal","position",510,"pressure",[40,90]))["ids"].array;
    assert(twins.length == 2);
    auto upper = get(cast(int)twins[1].integer);
    point(upper["nodes"][0]["anchor"],130,470);
    point(upper["nodes"][1]["anchor"],430,430);
    assert(upper["pressure"] == get(cast(int)twins[0].integer)["pressure"]);
    auto crossing = edit("pencil",obj("points",[[740,880],[860,980]],"symmetry","vertical",
        "color","#1675AE","taper","even","width",24,"opacity",50,"stabilizer","low"))["ids"].array;
    assert(crossing.length == 2);
    auto crossAlpha = call("sample",obj("x",800,"y",930))["alpha"].integer;
    assert(crossAlpha >= 127 && crossAlpha <= 129);
    auto centerLine = edit("pencil",obj("points",[[800,100],[800,180]],"symmetry","vertical",
        "color","#1030AF"))["ids"].array;
    assert(centerLine.length == 1);
    auto beforeRadial = drawing();
    reject("brush_stroke",obj("slot",3,"points",[[510,350],[510,150]],"symmetry","radial","position",550));
    reject("brush_stroke",obj("slot",3,"points",[[510,350],[510,150]],"symmetry","radial","sectors",17));
    reject("brush_stroke",obj("slot",3,"points",[[510,350],[510,150]],"sectors",5));
    reject("pencil",obj("points",[[510,350],[510,150]],"color","#1030AF","symmetry","vertical","center",[300,400]));
    reject("pencil",obj("points",[[510,350],[510,150]],"color","#1030AF","symmetry","radial","center",[0,0]));
    assert(beforeRadial == drawing());
    auto spokes = edit("brush_stroke",obj("slot",3,"points",[[510,350],[510,150]],"symmetry","radial",
        "sectors",4,"center",[510,350],"pressure",[30,80]))["ids"].array;
    assert(spokes.length == 4);
    auto east = get(cast(int)spokes[1].integer);
    point(east["nodes"][1]["anchor"],710,350);
    auto west = get(cast(int)spokes[3].integer);
    point(west["nodes"][1]["anchor"],310,350);
    assert(east["group"] == west["group"] && east["coat"] == west["coat"] && east["pressure"] == west["pressure"]);
    assert(call("sample",obj("x",800,"y",500))["alpha"].integer == 0);
    auto wheel = edit("pencil",obj("points",[[800,500],[800,380]],"symmetry","radial",
        "color","#1675AE","width",22,"opacity",50,"taper","even","stabilizer","high"))["ids"].array;
    assert(wheel.length == 6);
    point(get(cast(int)wheel[3].integer)["nodes"][1]["anchor"],800,620);
    auto hubAlpha = call("sample",obj("x",800,"y",500))["alpha"].integer;
    assert(hubAlpha >= 127 && hubAlpha <= 129);
    auto beforeFold = drawing();
    const beforeSends = sends;
    foreach (n; [2,3,7,15])
        reject("brush_stroke",obj("slot",3,"points",[[510,350],[540,150]],"symmetry","kaleidoscope","sectors",n));
    reject("pencil",obj("points",[[720,430],[750,300]],"color","#1030AF","symmetry","kaleidoscope","position",400));
    assert(sends == beforeSends);
    reject("pencil",obj("points",[[720,430],[750,300]],"color","#1030AF","symmetry","kaleidoscope","center",[30,50]));
    assert(beforeFold == drawing());
    auto folded = edit("brush_stroke",obj("slot",3,"points",[[510,350],[540,150]],"symmetry","kaleidoscope",
        "center",[510,350],"pressure",[25,90]))["ids"].array;
    assert(folded.length == 8);
    auto diagonal = get(cast(int)folded[1].integer);
    auto vertical = get(cast(int)folded[7].integer);
    point(diagonal["nodes"][1]["anchor"],710,320);
    point(vertical["nodes"][1]["anchor"],480,150);
    assert(diagonal["pressure"] == vertical["pressure"] && diagonal["coat"] == vertical["coat"]);
    auto distinct = edit("pencil",obj("points",[[800,500],[800,390]],"symmetry","kaleidoscope",
        "sectors",10,"color","#1675AE"))["ids"].array;
    assert(distinct.length == 5);
    // A symmetrical 128-point zigzag can return more than 128 IDs.
    int[][] zigzag;
    foreach (int i; 0 .. 128) zigzag ~= [55+5*i,i%2 ? 750 : 650];
    auto longLine = edit("pencil",obj("points",zigzag,"mode","fine","symmetry","vertical",
        "color","#1030AF"))["ids"].array;
    assert(longLine.length == 254);
    // Start a fresh client against the same saved drawing for the layer workflow.
    server.finish();
    server = new Server(false, execute, emit);
    auto stack = call("layers");
    assert(stack["layers"].array.length == 1 && stack["nextId"].integer == 2);
    edit("layer",obj("action","add","layer",2,"name","Highlights É"));
    assert(drawing.startsWith("GenesisArtStudio 10\n"));
    edit("layer",obj("action","rename","layer",2,"name","Light"));
    assert(call("layers")["layers"][1]["opacity"].integer == 100);
    edit("layer",obj("action","opacity","layer",2,"percent",42));
    assert(drawing.startsWith("GenesisArtStudio 11\n"));
    assert(call("layers")["layers"][1]["opacity"].integer == 42);
    assert(call("layers")["layers"][1]["blend"].str == "normal");
    edit("layer",obj("action","blend","layer",2,"mode","screen"));
    assert(drawing.startsWith("GenesisArtStudio 12\n"));
    assert(call("layers")["layers"][1]["blend"].str == "screen");
    reject("layer",obj("action","blend","layer",2));
    reject("layer",obj("action","blend","layer",2,"mode","unknown"));
    reject("layer",obj("action","opacity","layer",2,"mode","normal","percent",42));
    auto paleShape = obj("layer",2,"name","Mist","fill","#BAEAF2","fillOpacity",70,
        "nodes",[obj("anchor",[1100,800]),obj("anchor",[1400,800]),obj("anchor",[1250,900])]);
    reject("layer",obj("action","clip","layer",1));
    reject("layer",obj("action","clip","layer",2,"mode","normal"));
    edit("layer",obj("action","clip","layer",2));
    assert(drawing.startsWith("GenesisArtStudio 13\n"));
    auto clips = call("layers")["layers"];
    assert(!clips[0]["clipBase"].integer && clips[1]["clipBase"].integer == 1);
    reject("layer",obj("action","lower","layer",2));
    auto mistId = cast(int)edit("create_shape",paleShape)["id"].integer;
    assert(get(mistId)["clipBase"].integer == 1);
    edit("layer",obj("action","unclip","layer",2));
    assert(!get(mistId)["clipBase"].integer && drawing.startsWith("GenesisArtStudio 12\n"));
    assert(get(mistId)["layerOpacity"].integer == 42 && get(mistId)["fill"]["opacity"].integer == 70);
    assert(get(mistId)["layerBlend"].str == "screen");
    edit("layer",obj("action","blend","layer",2,"mode","multiply"));
    assert(get(mistId)["layerBlend"].str == "multiply");
    edit("layer",obj("action","blend","layer",2,"mode","normal"));
    assert(drawing.startsWith("GenesisArtStudio 11\n"));
    edit("remove",obj("id",mistId));
    reject("layer",obj("action","opacity","layer",2));
    reject("layer",obj("action","opacity","layer",2,"percent",101));
    reject("layer",obj("action","raise","layer",2,"percent",42));
    auto layerInk = edit("pencil",obj("layer",2,"color","#E63173","points",[[60,30],[160,45]]))["ids"];
    int lastInk = cast(int)layerInk[0].integer;
    assert(get(lastInk)["layer"].integer == 2 && get(lastInk)["layerOpacity"].integer == 42);
    auto under = edit("brush_stroke",obj("layer",1,"slot",2,"points",[[60,30],[160,45]]))["ids"];
    auto below = cast(int)under[0].integer;
    assert(get(below)["layer"].integer == 1);
    edit("layer",obj("action","assign","layer",2,"ids",[below]));
    assert(get(below)["layer"].integer == 2 && get(below)["layerOpacity"].integer == 42);
    edit("layer",obj("action","opacity","layer",2,"percent",0));
    assert(get(below)["visible"].boolean && get(below)["layerOpacity"].integer == 0);
    edit("layer",obj("action","opacity","layer",2,"percent",100));
    assert(drawing.startsWith("GenesisArtStudio 10\n"));
    edit("layer",obj("action","lower","layer",2));
    assert(call("layers")["layers"][0]["name"].str == "Light");
    edit("layer",obj("action","raise","layer",2));
    edit("layer",obj("action","hide","layer",2));
    auto concealed = get(below);
    assert(!concealed["visible"].boolean && concealed["objectVisible"].boolean);
    edit("layer",obj("action","show","layer",2));
    edit("layer",obj("action","add","layer",3,"name","Trial"));
    edit("layer",obj("action","remove","layer",3));
    edit("layer",obj("action","mask","layer",2));
    assert(drawing.startsWith("GenesisArtStudio 14\n"));
    auto maskRow = call("layers")["layers"][2];
    assert(maskRow["maskFor"].integer == 2 && maskRow["mask"].str == "hide");
    reject("layer",obj("action","mask","layer",2));
    reject("layer",obj("action","mask","layer",3));
    reject("layer",obj("action","mask","layer",1,"mode","normal"));
    reject("layer",obj("action","clip","layer",3));
    auto maskIDs = edit("pencil",obj("layer",3,"color","#EC2171","points",[[90,30],[160,55]]))["ids"];
    auto mark = cast(int)maskIDs[0].integer;
    assert(get(mark)["maskFor"].integer == 2 && get(below)["layerMask"].str == "hide");
    edit("layer",obj("action","reveal","layer",3));
    assert(get(below)["layerMask"].str == "reveal");
    edit("layer",obj("action","conceal","layer",3));
    auto unfiled = drawing();
    reject("layer",obj("action","folder","layer",1));
    reject("layer",obj("action","folder","layer",3,"name","Moon"));
    reject("layer",obj("action","collapse","layer",1,"name","Moon"));
    edit("layer",obj("action","folder","layer",1,"name","Moon"));
    edit("layer",obj("action","folder","layer",2,"name","Moon"));
    edit("layer",obj("action","collapse","layer",2));
    assert(drawing.startsWith("GenesisArtStudio 15\n"));
    foreach (member; call("layers")["layers"].array)
        assert(member["folder"].str == "Moon" && member["collapsed"].boolean);
    auto folderSource = drawing();
    reject("layer",obj("action","hide-folder","layer",3));
    reject("layer",obj("action","show-folder","layer",2,"name","Moon"));
    edit("layer",obj("action","hide-folder","layer",2));
    assert(drawing.startsWith("GenesisArtStudio 16\n"));
    foreach (member; call("layers")["layers"].array)
        assert(member["visible"].boolean && member["folderHidden"].boolean && !member["effectiveVisible"].boolean);
    assert(!get(below)["visible"].boolean && !get(mark)["visible"].boolean);
    reject("pencil",obj("layer",3,"color","#CC1111","points",[[60,30],[160,45]]));
    edit("layer",obj("action","show-folder","layer",1));
    assert(drawing() == folderSource && get(below)["visible"].boolean);
    edit("layer",obj("action","rename-folder","layer",1,"name","Planet"));
    edit("layer",obj("action","expand","layer",2));
    edit("layer",obj("action","unfile","layer",1));
    auto members = call("layers")["layers"];
    assert(!members[0]["folder"].str.length && members[2]["folder"].str == "Planet" &&
           !members[2]["collapsed"].boolean && members[2]["maskFor"].integer == 2);
    auto beforeOrder = drawing();
    edit("layer",obj("action","lower-folder","layer",2));
    auto reordered = call("layers")["layers"];
    assert(reordered[0]["id"].integer == 2 && reordered[1]["maskFor"].integer == 2 &&
           reordered[2]["id"].integer == 1 && get(mark)["maskFor"].integer == 2);
    reject("layer",obj("action","lower-folder","layer",2));
    edit("layer",obj("action","raise-folder","layer",2));
    assert(drawing() == beforeOrder);
    reject("layer",obj("action","below","layer",2));
    reject("layer",obj("action","raise","layer",1,"target",2));
    reject("layer",obj("action","above","layer",1,"target",3));
    reject("layer",obj("action","above","layer",2,"target",1));
    edit("layer",obj("action","folder-below","layer",2,"target",1));
    assert(call("layers")["layers"][0]["id"].integer == 2 && get(mark)["maskFor"].integer == 2);
    edit("layer",obj("action","folder-above","layer",2,"target",1));
    edit("layer",obj("action","above","layer",1,"target",2));
    assert(call("layers")["layers"][2]["id"].integer == 1 && get(below)["layer"].integer == 2);
    edit("layer",obj("action","below","layer",1,"target",2));
    assert(drawing() == beforeOrder);
    edit("layer",obj("action","dissolve","layer",2));
    assert(drawing() == unfiled);
    edit("layer",obj("action","release","layer",3));
    assert(get(below)["layerMask"].str == "none" && !get(mark)["visible"].boolean);
    assert(drawing.startsWith("GenesisArtStudio 10\n"));
    edit("layer",obj("action","lock","layer",2));
    assert(get(below)["locked"].boolean && !get(below)["objectLocked"].boolean);
    auto protectedFile = drawing();
    reject("remove",obj("id",below));
    reject("layer",obj("action","unlock","layer",2));
    reject("layer",obj("action","mask","layer",2));
    reject("layer",obj("action","clip","layer",2));
    reject("layer",obj("action","blend","layer",2,"mode","screen"));
    reject("layer",obj("action","opacity","layer",2,"percent",30));
    reject("layer",obj("action","hide","layer",2));
    reject("layer",obj("action","add","layer",4,"name","Light"));
    reject("layer",obj("action","assign","layer",1,"ids",[below]));
    reject("pencil",obj("layer",2,"color","#CC1111","points",[[60,30],[160,45]]));
    assert(protectedFile == drawing());
    // Start the duplication suite with a fresh client on the same saved revision.
    server.finish();
    server = new Server(false, execute, emit);
    assert(call("status")["revision"].integer == revision);
    reject("layer",obj("action","duplicate","layer",2));
    reject("layer",obj("action","duplicate-folder","layer",1));
    edit("layer",obj("action","add","layer",4,"name","Rocks"));
    edit("layer",obj("action","mask","layer",4));
    edit("layer",obj("action","folder","layer",4,"name","Coast"));
    edit("layer",obj("action","add","layer",6,"name","Foam"));
    edit("layer",obj("action","folder","layer",6,"name","Coast"));
    edit("layer",obj("action","clip","layer",6));
    edit("pencil",obj("layer",5,"color","#EC2171","points",[[90,30],[160,55]]));
    reject("layer",obj("action","duplicate","layer",5));
    reject("layer",obj("action","duplicate","layer",4,"target",1));
    reject("layer",obj("action","duplicate-folder","layer",6,"name","Reef"));
    auto copiedRows = edit("layer",obj("action","duplicate-folder","layer",6))["copies"];
    assert(copiedRows.array.length == 3);
    foreach (i; 0 .. 3)
        assert(copiedRows[i]["source"].integer == 4+i && copiedRows[i]["id"].integer == 7+i);
    auto coast = call("layers")["layers"];
    assert(coast[6]["folder"].str == "Coast copy" && coast[7]["maskFor"].integer == 7 &&
           coast[8]["clipBase"].integer == 7 && coast[5]["clipBase"].integer == 4);
    auto oneLayer = edit("layer",obj("action","duplicate","layer",9))["copies"];
    assert(oneLayer.array.length == 1 && oneLayer[0]["id"].integer == 10);
    edit("layer",obj("action","opacity","layer",10,"percent",18));
    auto foam = call("layers")["layers"];
    assert(foam[9]["opacity"].integer == 18 && foam[9]["clipBase"].integer == 7 &&
           foam[8]["opacity"].integer == 100 && foam[5]["opacity"].integer == 100);
    // Each independent artwork row is a variant. A mask or clip cannot
    // be used as its own target. The original coast remains untouched.
    server.finish();
    server = new Server(false, execute, emit);
    reject("layer",obj("action","show-only","layer",7));
    edit("layer",obj("action","add","layer",11,"name","Evening"));
    edit("layer",obj("action","folder","layer",11,"name","Coast copy"));
    edit("layer",obj("action","hide-folder","layer",11));
    const hiddenFile = drawing();
    foreach (badId; [8,9,10])
        reject("layer",obj("action","show-only","layer",badId));
    reject("layer",obj("action","show-only","layer",7,"target",11));
    assert(drawing() == hiddenFile);
    edit("layer",obj("action","show-only","layer",11));
    const solo = call("layers")["layers"];
    assert(!solo[6]["visible"].boolean && !solo[6]["folderHidden"].boolean &&
           solo[10]["effectiveVisible"].boolean && solo[7]["maskFor"].integer == 7 &&
           solo[8]["clipBase"].integer == 7 && solo[9]["opacity"].integer == 18);
    foreach (i; 0 .. 6) assert(solo[i] == foam[i]);
    const once = drawing();
    assert(call("layer",obj("revision",revision,"action","show-only","layer",11))["result"].str == "unchanged" &&
           once == drawing());
    edit("layer",obj("action","show-only","layer",7));
    const switched = call("layers")["layers"];
    assert(switched[6]["effectiveVisible"].boolean && !switched[10]["visible"].boolean &&
           switched[8]["visible"].boolean == foam[8]["visible"].boolean);
    edit("layer",obj("action","add","layer",12,"name","Twilight"));
    edit("layer",obj("action","folder","layer",12,"name","Coast copy"));
    edit("layer",obj("action","show-only","layer",7));
    edit("layer",obj("action","collapse","layer",11));
    edit("layer",obj("action","next-variant","layer",8));
    auto last = call("layers")["layers"];
    assert(last[11]["visible"].boolean && !last[6]["visible"].boolean && !last[10]["visible"].boolean &&
           last[11]["collapsed"].boolean);
    edit("layer",obj("action","next-variant","layer",9));
    auto middle = call("layers")["layers"];
    assert(middle[10]["visible"].boolean && middle[8]["clipBase"].integer == 7 &&
           !middle[11]["visible"].boolean && !middle[6]["visible"].boolean);
    edit("layer",obj("action","previous-variant","layer",11));
    assert(call("layers")["layers"] == last);
    server.finish();
    server = new Server(false, execute, emit);
    edit("layer",obj("action","add","layer",13,"name","Smile"));
    edit("layer",obj("action","folder","layer",13,"name","Mouth"));
    edit("layer",obj("action","add","layer",14,"name","Rest"));
    edit("layer",obj("action","folder","layer",14,"name","Mouth"));
    const restId = cast(int)edit("create_curve",obj("name","Rest line","layer",14,"start",[120,310],"outgoing",[240,40],
        "incoming",[600,150],"end",[750,250],"stroke","#CC3366","width",12))["id"].integer;
    const beforeSaturation = drawing();
    reject("adjust_saturation",obj("ids",[restId,restId],"mode","increase","percent",45,"channel","both"));
    reject("adjust_saturation",obj("ids",[restId],"mode","decrease","percent",101,"channel","both"));
    reject("adjust_saturation",obj("ids",[restId],"mode","decrease","percent",45,"channel","fill"));
    reject("adjust_saturation",obj("ids",[restId],"mode","decrease","percent",45,"channel","stroke","revision",1));
    assert(drawing() == beforeSaturation);
    const saturateAt = sends;
    auto saturated = edit("adjust_saturation",obj("ids",[restId],"mode","increase","percent",100,"channel","stroke"));
    assert(sends == saturateAt+1 && saturated["ids"] == J([restId]));
    assert(get(restId)["stroke"]["color"].str == "#FF0055");
    edit("adjust_saturation",obj("ids",[restId],"mode","decrease","percent",40,"channel","both"));
    assert(drawing() == beforeSaturation);
    const beforeSet = drawing();
    auto beforeLayers = call("layers")["layers"];
    auto thumb = obj("width",640,"height",400);
    auto viewArgs = obj("output",thumb,"grayscale",true);
    server.finish();
    server = new Server(true, execute, emit);
    const originalView = render(viewArgs,640,400);
    const trialView = render(obj("variants",[7,13],"revision",revision,"output",thumb,"grayscale",true),640,400);
    assert(originalView != trialView);
    // Inspect an unapplied expression after another read has used the
    // session's scratch document. No candidate geometry becomes current.
    auto facePoint = obj("x",115,"y",305,"width",12,"height",12);
    auto activeFrame = call("preview",obj("crop",facePoint,"scale",100));
    auto activeHit = call("inspect_pixel",obj("revision",revision,
        "previewId",activeFrame["mapping"]["previewId"],"x",5,"y",5));
    assert(activeHit["contributors"][0]["id"].integer == restId,activeHit.toString);
    auto otherFrame = call("preview",obj("variants",[7,13],"revision",revision,"crop",facePoint,"scale",100));
    get(restId);
    auto otherHit = call("inspect_pixel",obj("revision",revision,
        "previewId",otherFrame["mapping"]["previewId"],"x",5,"y",5));
    foreach (part; otherHit["contributors"].array) assert(part["id"].integer != restId);
    assert(drawing() == beforeSet);
    call("preview",obj("variants",[7,13]),true);
    reject("preview",obj("variants",[7,13],"revision",revision-1));
    reject("preview",obj("variants",[7,11]));
    reject("preview",obj("variants",[13,99]));
    reject("preview",obj("variants",[13,9]));
    reject("preview",obj("variants",[7,7]));
    reject("preview",obj("variants",[1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,64,65]));
    assert(render(viewArgs,640,400) == originalView && call("layers")["layers"] == beforeLayers);
    assert(drawing() == beforeSet);
    server.finish();
    server = new Server(false, execute, emit);
    reject("show_variants",obj("layers",[7,11]));
    reject("show_variants",obj("layers",[7,13],"revision",revision-1));
    auto offer = obj("revision",revision,"layers",[7,13]);
    const offeredAt = sends;
    auto shown = call("show_variants",offer);
    assert(sends == offeredAt+1 && shown["revision"].integer == revision &&
           shown["result"].str == "shown" && shown["layers"] == offer["layers"]);
    assert(call("show_variants",offer,true).str.canFind("cannot open a comparison"));
    assert(call("layers")["layers"] == beforeLayers && drawing() == beforeSet &&
           render(viewArgs,640,400) == originalView);
    reject("set_variants",obj("layers",[7,11]));
    reject("set_variants",obj("layers",[7,7]));
    reject("set_variants",obj("layers",[13,99]));
    reject("set_variants",obj("layers",[13,9]));
    reject("set_variants",obj("layers",[13,8]));
    assert(drawing() == beforeSet);
    const beforeVariantSend = sends;
    edit("set_variants",obj("layers",[7,13]));
    assert(sends == beforeVariantSend+1);
    assert(render(viewArgs,640,400) == trialView);
    assert(render(obj("revision",revision,"variants",[7,13],"output",thumb,"grayscale",true),640,400) == trialView);
    auto expression = call("layers")["layers"];
    assert(expression[6]["effectiveVisible"].boolean && !expression[10]["visible"].boolean &&
           !expression[11]["visible"].boolean && expression[12]["visible"].boolean &&
           !expression[13]["visible"].boolean && expression[7]["maskFor"].integer == 7 &&
           expression[8]["clipBase"].integer == 7);
    foreach (i; 0 .. 6) assert(expression[i] == last[i]);
    assert(call("set_variants",obj("revision",revision,"layers",[13,7]))["result"].str == "unchanged");
    assert(call("show_variants",obj("revision",revision,"layers",[13,7]))["result"].str == "unchanged");
    edit("layer",obj("action","lock","layer",8));
    const guarded = drawing();
    reject("show_variants",obj("layers",[14,11]));
    reject("preview",obj("variants",[14,11]));
    reject("set_variants",obj("layers",[14,11]));
    reject("layer",obj("action","previous-variant","layer",12));
    reject("layer",obj("action","show-only","layer",11));
    assert(drawing() == guarded);
    server.finish();
    server = new Server(false, execute, emit);
    int segment(int x, int y, int width)
    {
        return cast(int)edit("create_curve",obj("name","Guide line","layer",13,"start",[x,y],
            "outgoing",[x+10,y],"incoming",[x+width-10,y],"end",[x+width,y],
            "stroke","#105060","width",5))["id"].integer;
    }
    const creationStart = sends;
    const fixedId = segment(100,120,80), mobileId = segment(200,150,60), farId = segment(10,250,450);
    assert(sends == creationStart+9); // status, IDs and one put per new object
    // Stacking depends on the layer. Compare against the same unpaged list.
    const firstPage = call("objects",obj("limit",3));
    const pageStart = sends;
    auto pageOfOne = call("objects",obj("offset",1,"limit",1));
    assert(sends == pageStart+3 && pageOfOne["matches"][0] == firstPage["matches"][1] &&
           pageOfOne["nextOffset"].integer == 2 && pageOfOne["total"].integer > 2);
    const fixedPath = get(fixedId), movingPath = get(mobileId);
    const pairIds = [mobileId,fixedId];
    const beforeAlign = drawing();
    reject("align_objects",obj("ids",pairIds,"reference",farId,"alignment","left"));
    reject("align_objects",obj("ids",pairIds,"reference",fixedId,"alignment","middle"));
    reject("align_objects",obj("ids",pairIds,"reference",fixedId,"alignment","top","revision",1));
    reject("align_objects",obj("ids",[fixedId,mobileId,farId],"reference",fixedId,"alignment","center"));
    assert(beforeAlign == drawing() && movingPath == get(mobileId));
    const sentAlign = sends;
    auto aligned = edit("align_objects",obj("ids",pairIds,"reference",fixedId,"alignment","center"));
    assert(sends == sentAlign+1 && aligned["ids"] == J(pairIds) && aligned["reference"].integer == fixedId);
    point(get(mobileId)["nodes"][0]["anchor"],110,120);
    point(get(mobileId)["nodes"][1]["anchor"],170,120);
    assert(get(fixedId) == fixedPath);
    assert(call("align_objects",obj("revision",revision,"ids",pairIds,"reference",fixedId,
        "alignment","center"))["result"].str == "unchanged");
    edit("align_objects",obj("ids",pairIds,"reference",fixedId,"alignment","right"));
    point(get(mobileId)["nodes"][0]["anchor"],120,120);
    const spacingIds = [farId,mobileId,fixedId];
    const beforeSpacing = drawing();
    reject("distribute",obj("ids",pairIds,"axis","horizontal"));
    reject("distribute",obj("ids",spacingIds,"axis","diagonal"));
    reject("distribute",obj("ids",spacingIds,"axis","vertical","revision",1));
    reject("distribute",obj("ids",[fixedId,fixedId,farId],"axis","vertical"));
    assert(beforeSpacing == drawing());
    const spacingAt = sends;
    auto spaced = edit("distribute",obj("ids",spacingIds,"axis","horizontal"));
    assert(spaced["ids"] == J(spacingIds) && sends == spacingAt+1 && fixedPath == get(fixedId));
    point(get(mobileId)["nodes"][0]["anchor"],157.5,120);
    assert(call("distribute",obj("revision",revision,"ids",[fixedId,farId,mobileId],
        "axis","horizontal"))["result"].str == "unchanged");
    const lowerId = segment(300,401,60);
    edit("distribute",obj("ids",[lowerId,fixedId,farId],"axis","vertical"));
    point(get(farId)["nodes"][0]["anchor"],10,260.5);
    point(get(lowerId)["nodes"][0]["anchor"],300,401);
    const crowdedFile = drawing();
    assert(call("distribute",obj("ids",spacingIds,"axis","horizontal","mode","centers",
        "revision",revision))["result"].str == "unchanged");
    reject("distribute",obj("ids",spacingIds,"axis","horizontal","mode","edges"));
    assert(call("distribute",obj("ids",spacingIds,"axis","horizontal","mode","gaps","revision",revision),
        true).str.canFind("do not fit"));
    assert(drawing() == crowdedFile);
    const gapIds = [lowerId,mobileId,fixedId];
    const gapStart = sends;
    edit("distribute",obj("ids",gapIds,"axis","horizontal","mode","gaps"));
    assert(sends == gapStart+1 && fixedPath == get(fixedId));
    point(get(mobileId)["nodes"][0]["anchor"],210,120);
    point(get(mobileId)["nodes"][1]["anchor"],270,120);
    point(get(lowerId)["nodes"][0]["anchor"],300,401);
    assert(call("distribute",obj("ids",gapIds,"axis","horizontal","mode","gaps",
        "revision",revision))["result"].str == "unchanged");
    const sizingFile = drawing();
    reject("match_size",obj("ids",pairIds,"reference",farId,"dimensions","width"));
    reject("match_size",obj("ids",pairIds,"reference",fixedId,"dimensions","length"));
    reject("match_size",obj("ids",pairIds,"reference",fixedId,"dimensions","width","revision",1));
    reject("match_size",obj("ids",pairIds,"reference",fixedId,"dimensions","height"));
    assert(call("match_size",obj("ids",pairIds,"reference",fixedId,"dimensions","both",
        "revision",revision),true).str.canFind("nonzero"));
    assert(call("match_size",obj("ids",[fixedId,farId],"reference",farId,"dimensions","width",
        "revision",revision),true).str.canFind("scaling limits"));
    assert(sizingFile == drawing());
    const sizeAt = sends;
    auto sizeResult = edit("match_size",obj("ids",pairIds,"reference",fixedId,"dimensions","width"));
    assert(sizeResult["ids"] == J(pairIds) && sizeResult["reference"].integer == fixedId &&
           sends == sizeAt+1 && fixedPath == get(fixedId));
    point(get(mobileId)["nodes"][0]["anchor"],200,120);
    point(get(mobileId)["nodes"][1]["anchor"],280,120);
    assert(call("match_size",obj("ids",pairIds,"reference",fixedId,"dimensions","width",
        "revision",revision))["result"].str == "unchanged");
    server.finish();
    server = new Server(false, execute, emit);
    const exactFile = drawing();
    reject("resize_objects",obj("ids",gapIds));
    reject("resize_objects",obj("ids",gapIds,"width",130,"revision",1));
    reject("resize_objects",obj("ids",gapIds,"width",8193));
    reject("resize_objects",obj("ids",gapIds,"width",130,"height",0));
    reject("resize_objects",obj("ids",pairIds,"height",10));
    reject("resize_objects",obj("ids",gapIds,"width",260,"height",562));
    assert(exactFile == drawing());
    const exactAt = sends;
    auto exactResult = edit("resize_objects",obj("ids",gapIds,"width",130));
    assert(exactResult["ids"] == J(gapIds) && sends == exactAt+1);
    point(get(fixedId)["nodes"][0]["anchor"],165,190.25);
    point(get(lowerId)["nodes"][1]["anchor"],295,330.75);
    edit("resize_objects",obj("ids",gapIds,"height",281));
    assert(fixedPath == get(fixedId));
    edit("resize_objects",obj("ids",gapIds,"width",260,"height",140));
    point(get(fixedId)["nodes"][0]["anchor"],100,190.5);
    point(get(lowerId)["nodes"][1]["anchor"],360,330.5);
    assert(call("resize_objects",obj("ids",gapIds,"width",260,"height",140,
        "revision",revision))["result"].str == "unchanged");
    const bentId = segment(100,300,200);
    const bendFile = drawing();
    reject("bend",obj("id",bentId,"edge",0,"t",0,"dx",0,"dy",-45));
    reject("bend",obj("id",bentId,"edge",0,"t",1,"dx",0,"dy",-45));
    reject("bend",obj("id",bentId,"edge",1,"t",0.5,"dx",0,"dy",-45));
    reject("bend",obj("id",bentId,"edge",0,"t",0.5,"dx",0,"dy",-45,"revision",1));
    assert(drawing() == bendFile);
    const bendsAt = sends;
    auto pulled = edit("bend",obj("id",bentId,"edge",0,"t",0.5,"dx",0,"dy",-45));
    assert(pulled["id"].integer == bentId && sends == bendsAt+1);
    const bentNodes = get(bentId)["nodes"];
    point(bentNodes[0]["anchor"],100,300);
    point(bentNodes[0]["outgoing"],110,240);
    point(bentNodes[1]["incoming"],290,240);
    point(bentNodes[1]["anchor"],300,300);
    edit("bend",obj("id",bentId,"edge",0,"t",0.5,"dx",0,"dy",45));
    assert(drawing() == bendFile);
    const loopId = cast(int)edit("create_shape",obj("name","Closed bend","layer",13,"fill","#527AD2",
        "nodes",[obj("anchor",[120,240]),obj("anchor",[400,100]),obj("anchor",[600,240])]))["id"].integer;
    const beforeBend = get(loopId)["nodes"];
    edit("bend",obj("id",loopId,"edge",2,"t",0.5,"dx",15,"dy",30));
    const afterBend = get(loopId)["nodes"];
    assert(beforeBend[1] == afterBend[1] && beforeBend[0]["outgoing"] == afterBend[0]["outgoing"] &&
           beforeBend[2]["incoming"] == afterBend[2]["incoming"]);
    point(afterBend[0]["incoming"],140,280);
    point(afterBend[2]["outgoing"],620,280);
    server.finish();
    server = new Server(false, execute, emit);
    edit("width",obj("id",fixedId,"width",23));
    const priorAppearance = drawing(), oldDest = get(bentId);
    const styleStart = sends;
    reject("match_appearance",obj("source",fixedId,"ids",[fixedId,bentId]));
    reject("match_appearance",obj("source",fixedId,"ids",[bentId,bentId]));
    assert(sends == styleStart);
    reject("match_appearance",obj("source",fixedId,"ids",[bentId,loopId]));
    reject("match_appearance",obj("source",fixedId,"ids",[bentId],"revision",1));
    assert(drawing() == priorAppearance);
    const styleIds = [bentId,mobileId];
    const beforeStyle = sends;
    auto appearance = edit("match_appearance",obj("source",fixedId,"ids",styleIds));
    assert(sends == beforeStyle+1 && appearance["ids"] == J(styleIds) && appearance["source"].integer == fixedId);
    assert(get(bentId)["width"].integer == 23 && get(mobileId)["width"].integer == 23 &&
           get(bentId)["nodes"] == oldDest["nodes"]);
    assert(call("match_appearance",obj("source",fixedId,"ids",styleIds,"revision",revision))["result"].str == "unchanged");
    auto primitiveArgs = obj("name","Light","layer",13,"kind","star","start",[10,20],
                             "end",[210,220],"fill","#678ABC","tips",5,"depth",55);
    const beforePrimitive = drawing();
    reject("create_primitive",obj("name","Bad","kind","polygon","start",[10,20],"end",[30,40],"fill","#ffffff"));
    reject("create_primitive",obj("name","Bad","kind","oval","start",[10,20],"end",[30,40],"tips",4,"fill","#ffffff"));
    reject("create_primitive",obj("name","Bad","kind","star","start",[10,20],"end",[10,40],"tips",4,"fill","#ffffff"));
    assert(beforePrimitive == drawing());
    const starId = cast(int)edit("create_primitive",primitiveArgs)["id"].integer;
    auto star = get(starId);
    assert(star["nodes"].array.length == 10 && star["fill"]["color"].str == "#678ABC");
    point(star["nodes"][0]["anchor"],110,20);
    const roundId = cast(int)edit("create_primitive",obj("name","Badge","layer",13,"kind","rounded",
        "start",[220,140],"end",[20,40],"stroke","#112233"))["id"].integer;
    point(get(roundId)["nodes"][0]["anchor"],40,40);
    const repeatStart = drawing();
    reject("repeat_grid",obj("ids",[roundId],"columns",2,"rows",1,"step",[0,0]));
    reject("repeat_grid",obj("ids",[starId,starId],"columns",2,"rows",2,"step",[30,40]));
    reject("repeat_ring",obj("ids",[starId],"count",4,"center",[0,0]));
    reject("repeat_grid",obj("ids",[roundId],"columns",2,"rows",1,"step",[-500,0]));
    assert(drawing() == repeatStart);
    auto gridCopies = edit("repeat_grid",obj("ids",[roundId,starId],"columns",2,"rows",2,"step",[45.5,50]))["copies"].array;
    assert(gridCopies.length == 6 && gridCopies[0]["source"] == gridCopies[4]["source"] &&
           gridCopies[0]["id"] != gridCopies[4]["id"]);
    foreach (pair; gridCopies[4..6]) if (pair["source"].integer == roundId)
        point(get(cast(int)pair["id"].integer)["nodes"][0]["anchor"],85.5,90);
    auto ringCopies = edit("repeat_ring",obj("ids",[roundId],"count",4,"center",[120,120]))["copies"].array;
    assert(ringCopies.length == 3 && ringCopies[0]["source"].integer == roundId);
    point(get(cast(int)ringCopies[0]["id"].integer)["nodes"][0]["anchor"],200,40);
    const measuring = drawing();
    auto measured = call("measure",obj("ids",[roundId]));
    point(measured["upperLeft"],20,40);
    point(measured["center"],120,90);
    assert(measured["width"].get!double == 200 && measured["height"].get!double == 100);
    reject("position",obj("ids",[roundId],"reference","center","point",[0,0]));
    assert(drawing() == measuring);
    edit("position",obj("ids",[roundId],"reference","center","point",[165.5,145]));
    point(call("measure",obj("ids",[roundId]))["upperLeft"],65.5,95);
    edit("position",obj("ids",[roundId,starId],"reference","upper-left","point",[50,55]));
    point(call("measure",obj("ids",[roundId,starId]))["upperLeft"],50,55);
    assert(get(roundId)["nodes"][0]["anchor"][1].get!double == 130);
    // A valid 2,048-ID request reaches Studio and fails there on missing IDs.
    // The bridge must reject an over-limit array before writing to the pipe.
    uint[] manyIds;
    foreach (i; 0 .. 2048) manyIds ~= uint.max-1-i;
    const batchStart = sends;
    reject("resize_objects",obj("ids",manyIds,"width",90));
    assert(sends == batchStart+1);
    manyIds ~= 1234;
    reject("resize_objects",obj("ids",manyIds,"width",90));
    assert(sends == batchStart+1);
    server.finish();
    server = new Server(false,execute,emit);
    // Dense translucency can require multiple bounded replies for one pixel.
    edit("layer",obj("action","add","layer",15,"name","Thin glaze"));
    const glaze = cast(int)edit("create_shape",obj("name","Film","layer",15,"fill","#123456","fillOpacity",2,
        "nodes",[obj("anchor",[1390,920]),obj("anchor",[1450,920]),
                 obj("anchor",[1450,980]),obj("anchor",[1390,980])]))["id"].integer;
    auto denseRef = captureScene([glaze]);
    auto glazeCopies = edit("repeat_grid",obj("ids",[glaze],"columns",10,"rows",10,"step",[1,1]));
    auto beforeGlaze = drawing();
    const packets = sends;
    auto diff = changesSince(denseRef);
    const reads = sends-packets;
    assert(diff["total"].integer==99 && diff["protectedChanges"].integer==0 &&
           diff["nextOffset"].integer==24 && reads<diff["objects"].integer && diff["objects"].integer>=100);
    auto tail = changesSince(denseRef,96);
    assert(tail["findings"].array.length==3 && tail["nextOffset"].type==Kind.null_);
    auto again = captureScene();
    auto repeatScene = changesSince(again);
    assert(repeatScene["total"].integer==0 && repeatScene["pixels"]["changedCells"].integer==0);
    auto sceneReport = "Scene review  " ~ diff["objects"].integer.to!string ~ " paths, " ~
        reads.to!string ~ " requests, 99 additions, 0 unchanged findings, 0 protected changes\n";
    auto glazeFrame = call("preview",obj("crop",obj("x",1400,"y",940,"width",1,"height",1),"scale",100));
    auto query = obj("revision",revision,"previewId",glazeFrame["mapping"]["previewId"],"x",0,"y",0);
    auto pageOne = call("inspect_pixel",query);
    assert(pageOne["contributors"].array.length == 96 && pageOne["nextOffset"].integer == 96);
    assert(pageOne["contributors"][0]["id"] == glazeCopies["copies"][98]["id"]);
    query["offset"] = 96;
    auto pageTwo = call("inspect_pixel",query);
    assert(pageTwo["contributors"][3]["id"].integer == glaze && pageTwo["count"] == pageOne["count"]);
    query["offset"] = pageOne["count"];
    call("inspect_pixel",query,true);
    assert(beforeGlaze == drawing());
    foreach (tool; tools) assert(tool["name"].str["studio_".length..$] in called);
    auto report = sceneReport ~ "PASS  MCP discovery, read-only mode, cancellation and all " ~
                  called.length.to!string ~ " vector tools plus four paint tools against D Live\n";
    DWORD wrote;
    assert(WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), report.ptr, cast(uint)report.length, &wrote, null));
}
