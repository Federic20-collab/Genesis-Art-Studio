// SPDX-License-Identifier: 0BSD
module tools.checks;

import tools.targets;
import tools.sheets;
import tools.buildcore;
import tools.journals;
import tools.exports;
import std.algorithm : canFind;
import std.exception : enforce;
import std.stdio : writeln;
import std.process : pipeProcess,wait,Redirect,Config;
import std.string : splitLines,join,startsWith,strip;
import std.json : J=JSONValue,parseJSON;
import std.file : exists,copy,remove;
import std.conv : to;

private void assistantTest()
{
    auto exe=absolute("build/studio-mcp.exe");
    writeln(invoke([exe,"--live","--self-test"]).strip);
    enum init=q"EOS
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{}}}
EOS";
    string call(string name,string args="{}")
    {
        return "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\""~name~"\",\"arguments\":"~args~"}}\n";
    }
    foreach(paint;[false,true])
    {
        auto args=["--read-only"];
        if(paint) args~="--paint";
        auto config=parseJSON(invoke([exe]~args~"--config"))["mcpServers"][paint?"genesis-art-studio-paint":"genesis-art-studio"];
        enforce(config["command"].str==exe && strings(config["args"])==args,"Incorrect assistant configuration");
        auto child=pipeProcess([exe]~args,Redirect.stdin|Redirect.stdout,null,Config.suppressConsole);
        child.stdin.write(init);
        child.stdin.write(call(paint?"paint_stroke":"studio_remove"));
        child.stdin.writeln(paint?q"EOS
{"jsonrpc":"2.0","id":3,"method":"tools/list","params":{}}
EOS".strip:q"EOS
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"studio_get","arguments":{"id":0}}}
EOS".strip);
        child.stdin.close();
        J[long] replies;
        foreach(line;child.stdout.byLine())
        {
            auto result=parseJSON(line.idup);
            auto id=result["id"].integer;
            enforce(!(id in replies),"Duplicate assistant reply");
            replies[id]=result;
        }
        enforce(wait(child.pid)==0 && replies.length==3 && replies[1]["result"]["protocolVersion"].str=="2025-11-25" &&
            replies[2]["error"]["code"].integer==-32602,"Read-only assistant must refuse changes");
        auto third=replies[3]["result"];
        if(paint)
        {
            string[] names;
            foreach(t;third["tools"].array) names~=t["name"].str;
            enforce(names==["paint_info","paint_sample","paint_view"],"Unexpected read-only paint catalog");
        }
        else enforce(third["isError"].boolean && third["content"][0]["text"].str.startsWith("Invalid arguments.id."),
            "Invalid object accepted");
    }
    {
        auto child=pipeProcess([exe,"--paint","--jsonl","--read-only","--text-only"],
            Redirect.stdin|Redirect.stdout,null,Config.suppressConsole);
        child.stdin.writeln("{\"name\":\"discover\"}");
        child.stdin.writeln("{\"name\":\"paint_view\"}");
        child.stdin.writeln("{\"name\":\"paint_stroke\"}");
        child.stdin.write("{\"name\":\"discover\"}");
        child.stdin.close();
        J[] lines;
        foreach(line;child.stdout.byLine()) lines~=parseJSON(line.idup);
        enforce(wait(child.pid)==0 && lines.length==3 && lines[0]["ok"].boolean &&
                lines[0]["result"]["tools"].array.length==2 && !lines[0]["result"]["imageOutput"].boolean &&
                !lines[1]["ok"].boolean && !lines[2]["ok"].boolean,"Text-only discovery and refusals");
    }
    auto root=fresh("assistant");
    writeln(invoke([absolute("build/mcp_tests.exe")],root));
    {
        enforce(digest(root~"/route-a.gaspaint")==digest(root~"/route-b.gaspaint"),
            "MCP and JSON Lines produced different journals");
        writeln("PASS  Same task, native command, PNG, protected pixels and journal after adapter change and rollback");
        auto projected=Image(root~"/projection0.png");
        auto base=Image(root~"/projection2.png");
        auto relief=Image(root~"/projection5.png");
        projected.size(64,40);base.size(64,40);relief.size(64,40);
        foreach(x;0..64)
            enforce((projected.pixel(x,20)>>24)==255 && base.pixel(x,20)==0xfff49b12 &&
                relief.pixel(x,20)==0xffbfbfbf,"Projected assistant seam mismatch");
        auto page=Image(root~"/page.png");
        foreach(p;[[0,0],[511,0],[0,511],[511,511],[128,128]])
            enforce(page.pixel(p[0],p[1])==cast(uint)-4574464,"Incorrect page pixel");
        foreach(mode;0..4)
        {
            auto crop=Image(root~"/crop"~mode.to!string~".png");
            crop.size(10,10);
            foreach(y;0..10) foreach(x;0..10)
            {
                auto p=page.pixel(121+2*x,119+(2*y+1)*21/20);
                if(mode==1)
                {
                    uint gray=(54*((p>>16)&255)+183*((p>>8)&255)+19*(p&255)+128)>>8;
                    p=(p&0xff000000)|gray*0x010101;
                }
                enforce(p==crop.pixel(x,y),"Assistant paint crop mismatch");
            }
        }
    }
    discard(root);
}

private void loadProfiles(bool detail)
{
    auto root=fresh("profiles");
    copy(detail?"art/mira-001/Mira.genart":"art/eye-001/Lagoon-Prism.genart",
        root~(detail?"/sleeve.genart":"/legacy.genart"));
    foreach(name;detail?["phase158-standard","phase158-wide","phase158-combined","phase158-standard"]:
                        ["phase156-1024","phase156-2048","phase156-1024"])
    {
        writeln(invoke([absolute("build/"~name~".exe")],root));
        if(detail) foreach(leaf;["detail.svg","dense.genart"])
            if(exists(root~"/"~leaf)) remove(root~"/"~leaf);
    }
    discard(root);
}

private void fileTest(string name,string exe)
{
    auto root=fresh(name);
    string path(string leaf) {return root~"/"~leaf;}
    string line(string leaf) {return textOf(path(leaf)).splitLines.join(" ");}
    if(name=="desktop_tests")
    {
        copy("art/mira-001/Mira.genart",path("vector.genart"));
        runChild(exe,root,"terrain.log");
        copy(path("terrain.log"),"build/paint-terrain.log");
        auto img=Image(path("hybrid.png"));
        img.size(2400,3200);
        enforce((img.pixel(1200,1600)&0xffffff)==0x02ac56 && exists(path("material.gastiles")),"Hybrid paint mismatch");
        foreach(leaf;["desktop","brush","layers","surface","ground","projection","islands","keyboard"])
            copy(path(leaf~".png"),"build/paint-"~leaf~".png");
    }
    else if(name=="production_tests")
    {
        runChild(exe,root,"timings.txt",0,false,true);
        auto img=Image(path("dense.png"));
        img.size(8192,8192);
        enforce(!(img.pixel(0,0)>>24),"8K margin");
        foreach(i;0..2048)
            enforce(img.pixel((i%64)*128+64,(i>>6)*256+128)==0xff407000+i,"8K center mismatch "~i.to!string);
    }
    else
    {
        auto log=invoke([exe],root);
        if(log.length) writeln(log);
        if(name=="atlas_tests")
        {
            foreach(leaf;["block","atlas","cut","plane","sphere"])
                copy(path(leaf~".png"),"build/paint-"~leaf~".png");
            writeln("PASS  Projected seam, isolation, tangent, padding, view exports and replay");
        }
        if(name=="preset_tests")
        {
            enforce(line("sheet.gasguides")=="GenesisArtStudioGuides 1 columns 4 halfHeads 16 margin 10 divisions 0 landmarks 1 shoulders 18 waist 44 hips 51 knees 75" &&
              line("expression.gaslook")=="GenesisArtStudioVariants 1 choices 2 base 2 \"Eyes\" \"Blink softly\" base 3 \"Mouth\" \"Sourire é\"" &&
              line("proposal.gaslook")=="GenesisArtStudioVariants 1 choices 1 base 3 \"Iris\" \"Amber\"","Unexpected preset or expression");
        }
        if(name=="eye_tests")
        {
            foreach(leaf;["A.genart","B.genart","A.svg","B.svg","A.png","B.png","pair.png","Gradient.genart",
                      "Gradient.svg","Gradient.png","Prism.genart","Prism.svg","Prism.png","Amber-Orbit.genart"])
            {
                string sample=leaf.startsWith("Amber")?"art/orbit-001/":"art/eye-001/Lagoon-";
                enforce(digest(sample~leaf)==digest(path(leaf)),"Changed example "~leaf);
            }
        }
    }
    discard(root);
}

void testTarget(string name,string exe)
{
    if(name=="raster_tests") rasterRecovery(exe);
    else if(name=="endurance_tests") endurance(exe);
    else if(name=="sample_tests") invoke([exe]); // Loads art relative to the source root.
    else if(name=="document_tests") documents(exe);
    else if(name=="mcp_tests") assistantTest();
    else if(name=="phase156-2048") loadProfiles(false);
    else if(name=="phase158-combined") loadProfiles(true);
    else if(name=="studio-mcp") writeln(invoke([exe,"--live","--self-test"]));
    else if(name=="bridge_fixture" || name.startsWith("phase15")) return;
    else if(name=="studio-sheet") sheets(exe);
    else fileTest(name,exe);
    writeln("PASS  ",name);
}
