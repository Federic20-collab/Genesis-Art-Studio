// SPDX-License-Identifier: 0BSD
module check;

import tools.targets;
import tools.buildcore;
import tools.project;
import tools.release;
import tools.exports;
import tools.checks;
import tools.keyboard : keyboardCheck;
import std.stdio : writeln,stderr;
import std.exception : enforce;
import std.file : write;
import std.string : startsWith,splitLines;

int main(string[] args)
{
    try
    {
        if(args.length==2 && args[1]=="--publish") {publishRelease();return 0;}
        bool ci=args.length==2 && args[1]=="--release";
        if(ci) prepareRunner();
        bool update,candidate,stage,keyboard;
        string focus;
        foreach(arg;args[1..$])
        {
            if(arg=="--standalone" || ci) stage=true;
            else if(arg=="--keyboard") keyboard=true;
            else if(arg=="--candidate") candidate=true;
            else if(arg=="--update-hashes") update=true;
            else if(arg.startsWith("--test=")) { focus=arg[7..$];candidate=true; }
            else throw new Exception("Unknown option "~arg);
        }
        if(focus=="bridge_fixture") focus="mcp_tests";
        if(focus=="phase156-1024") focus="phase156-2048";
        if(focus=="phase158-standard" || focus=="phase158-wide") focus="phase158-combined";
        enforce(!keyboard || !focus.length || focus=="studio","Use --keyboard with studio or a full build.");
        enforce(!(stage && candidate),"Standalone tests require the primary build.");
        enforce(!focus.length || !update,"Refresh checksums only with the full suite.");
        startImages();scope(exit) stopImages();
        auto before=focus.length?"":checksums(update);
        Builder builder;
        builder.initialize(candidate);
        bool ran;
        foreach(t;targets())
        {
            if(focus.length && t.name!=focus &&
                !(focus=="mcp_tests" && (t.name=="bridge_fixture"||t.name=="studio-mcp")) &&
                !(focus=="phase156-2048" && t.name.startsWith("phase156-")) &&
                !(focus=="phase158-combined" && t.name.startsWith("phase158-"))) continue;
            auto exe=builder.build(t);
            ran=true;
            if(t.windowed)
            {
                if(keyboard) keyboardCheck(exe);
                builder.install(t,exe);
            }
            else testTarget(t.name,exe);
        }
        enforce(ran,"Unknown test "~focus);
        if(!focus.length)
        {
            enforce(before==checksums(update),"Inputs changed during verification.");
            if(stage) stageRelease(ci);
            if(update) write("SHA256SUMS",before);
            writeln("PASS  Rights, inputs, licenses and ",before.splitLines.length-1," hashes.");
        }
        return 0;
    }
    catch(Exception e) {stderr.writeln(e.file,"(",e.line,"): ",e.msg);return 1;}
}
