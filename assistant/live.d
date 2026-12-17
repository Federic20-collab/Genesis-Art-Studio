// SPDX-License-Identifier: 0BSD
module assistant.live;

import assistant.pipe : LivePipe;
import core.sys.windows.winbase : CloseHandle,CreateEventW,ReadFile,WriteFile,GetStdHandle,
    STD_OUTPUT_HANDLE,STD_ERROR_HANDLE,STD_INPUT_HANDLE;
import core.sys.windows.windef : DWORD;
import std.algorithm : canFind;
import std.conv : to;
import std.exception : enforce;
import std.string : strip,startsWith,endsWith,split,join;
import std.utf : validate;
import studio.document : liveLineBytes;

private void say(string s,DWORD channel=STD_OUTPUT_HANDLE)
{
    DWORD size;
    auto line=s~"\n";
    auto handle=GetStdHandle(channel);
    while (line.length)
    {
        enforce(WriteFile(handle,line.ptr,cast(uint)line.length,&size,null) && size,"Live output disconnected.");
        line=line[size..$];
    }
}
private string request(string input,uint revision)
{
    auto s=input.strip;
    validate(s);
    enforce(s.length && !s.canFind('\n') && !s.canFind('\r') && !s.canFind('\0'),
            "Expected one nonempty command per line.");
    enum whole=["status","pose","capacity","capacity history","capacity gradients",
        "capacity history gradients","guides","selection","layers","brushes"];
    enum prefixes=["inspect-pixel ","propose-edit ","review-edit ","edit-image ","resolve-edit ",
        "check-seam ","preview-isolate ","preview-map ","preview-map-variants ","preview-next ",
        "get ","at ","palette ","sample ","find-color "];
    bool plain=whole.canFind(s);
    foreach(prefix;prefixes) if (s.startsWith(prefix)) plain=true;
    if (!plain)
    {
        enforce(revision,"Read status and supply --revision NUMBER for edits.");
        s=revision.to!string~" "~s;
    }
    enforce(s.length<liveLineBytes,"Live command is too long.");
    return s;
}

private uint nextRevision(string reply,uint previous)
{
    auto words=reply.split();
    enforce(words.length>=3 && words[0]=="ok","Studio rejected the request. "~reply);
    const current=words[1].to!uint;
    return previous && reply.endsWith(" saved") ? current : previous;
}

private void selfTest()
{
    enforce(request("status",0)=="status" && request("get 100",9)=="get 100" &&
        request("palette lagoon",0)=="palette lagoon" &&
        request("move 77 -1 11",9)=="9 move 77 -1 11");
    enforce(nextRevision("ok 10 saved",9)==10 && nextRevision("ok 12 status",10)==10);
    foreach(bad;["","status\nmove 2 3 4","move 77 -1 11","unknown"])
    {
        bool rejected;
        try {request(bad,0);} catch(Exception e) {rejected=true;}
        enforce(rejected);
    }
    say("PASS  Live command boundaries, input validation and saved revision tracking");
}

int liveMain(string[] args)
{
    try
    {
        if (args.length==1 && args[0]=="--self-test") {selfTest();return 0;}
        if (args.length==1 && args[0]=="--help")
        {
            say("studio-mcp --live [--revision NUMBER] [COMMAND | --stdin]");
            return 0;
        }
        uint revision;
        if (args.length && args[0]=="--revision")
        {
            enforce(args.length>=2,"Missing revision.");
            revision=args[1].to!uint;
            args=args[2..$];
        }
        LivePipe connection;
        connection.cancelled=CreateEventW(null,true,false,null);
        enforce(connection.cancelled !is null,"Cannot allocate cancellation event.");
        scope(exit) {connection.close();CloseHandle(connection.cancelled);}
        void run(string command)
        {
            const reply=connection.send(request(command,revision));
            revision=nextRevision(reply,revision);
            say(reply);
        }
        if (args.length==1 && args[0]=="--stdin")
        {
            char[liveLineBytes] line=void;
            char[4096] input=void;
            size_t used;
            DWORD count;
            auto source=GetStdHandle(STD_INPUT_HANDLE);
            while (ReadFile(source,input.ptr,input.length,&count,null) && count)
                foreach(c;input[0..count])
                {
                    if (c=='\n')
                    {
                        run(line[0..used].idup);
                        used=0;
                    }
                    else
                    {
                        enforce(used<line.length,"Input line too long.");
                        line[used++]=c;
                    }
                }
            enforce(!used,"Missing final newline. The partial command was discarded.");
        }
        else run(args.length?args.join(" "):"status");
        return 0;
    }
    catch(Exception e) {say(e.msg,STD_ERROR_HANDLE);return 1;}
}
