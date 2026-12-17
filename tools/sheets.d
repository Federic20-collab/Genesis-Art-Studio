// SPDX-License-Identifier: 0BSD
module tools.sheets;

import tools.buildcore;
import tools.exports : Image;
import std.file : mkdir,write,copy,append,exists;
import std.string : replace,toUpper,strip;
import std.algorithm : canFind;
import std.json : J=JSONValue,parseJSON;
import std.exception : enforce;
import std.math : abs;
import std.stdio : writeln;

void sheets(string exe)
{
    auto root=fresh("sheet");
    string path(string leaf) {return root~"/"~leaf;}
    string run(string[] args,bool reject=false){return invoke([exe]~args,root,reject?1:0);}
    J record(string folder){return jsonFile(path(folder~"/Character.json"));}
    void change(string leaf,string from,string to)
    {
        auto original=textOf(path(leaf));
        enforce(original.canFind(from),"Missing fixture input "~leaf);
        write(path(leaf),original.replace(from,to));
    }
    mkdir(path("source"));mkdir(path("working"));
    enum names=["Front","Side","Back","ThreeQuarter"];
    enum families=["Whole","Body","Clothes","Hair","Accessories"];
    foreach(name;names)
    {
        auto input=textOf("art/eye-001/Lagoon-Variants.genart").replace("\"Brow / underside\"","\"Hair / underside\"")
            .replace("\"Fold / arch\"","\"Coat / seam\"").replace("\"Fold / tail\"","\"Pin / tail\"")
            .replace("\"Lashes and light\"","\"Hair\"").replace("\"Fine lines\"","\"Accessories\"")
            .replace("\"Lagoon blue\"","\"Clothes\"");
        if(name=="Side") input=input.replace("node 234 254","node 246 260");
        foreach(folder;["source/","working/"])
        {
            write(path(folder~name~".genart"),input);
            copy("art/pose-001/Weight-Shift.gasguides",path(folder~name~".gasguides"));
            copy("art/eye-001/Amber-Lift.gaslook",path(folder~name~".gaslook"));
        }
    }
    auto capture=["capture","Lagoon study","source","v1"];
    run(capture);run(capture,true);
    auto first=record("v1"),a=first["views"];
    foreach(key;["Brow","Hair","Coat","Pin"]) enforce(first["featureViews"][key].array.length==4,"Feature "~key);
    enforce(first["version"].integer==1 && a["Side"]["joints"].object.length==16 &&
        a["Front"]["ratios"]["torso"].get!double>0 && a["Front"]["choices"].array.length==2 &&
        a["Front"]["features"]["Brow"][0]["anchors"].integer==5 && a["Front"]["preview"]!=a["Side"]["preview"],
        "Character definition");
    change("working/Back.genart","fill #56334A on","fill #AD8651 on");
    change("working/Front.gasguides","left-wrist 337000","left-wrist 343000");
    change("working/Side.gasguides","head 471000 118000","head 471000 148000");
    auto delta=parseJSON(run(["compare","v1","working"]));
    enforce(delta["Back"]["changedIds"].array.length==1 && delta["Back"]["changedIds"][0].integer==1 &&
        delta["Front"]["movedJoints"][0].str=="left-wrist" && !delta["Side"]["changedIds"].array.length &&
        delta["Front"]["poseChanged"].boolean && delta["versusFront"]["Side"]["levelDriftOverTwoPercent"][0].str=="head",
        "Incorrect differences");
    run(["preview","v1","working","v2","Brow","56334A","2166AF","ThreeQuarter"]);
    auto second=record("v2"),b=second["views"],changes=second["changes"];
    enforce(changes["changed"].integer==2 && changes["views"]["Back"]["preserved"][0].integer==1 &&
        changes["views"]["ThreeQuarter"]["excluded"].boolean &&
        b["Front"]["features"]["Brow"][0]["color"].str=="2166AF" &&
        b["Side"]["features"]["Brow"][0]["color"].str=="2166AF" &&
        b["Side"]["features"]["Brow"][0]["bounds"][0]==a["Side"]["features"]["Brow"][0]["bounds"][0] &&
        b["Back"]["features"]["Brow"][0]["color"].str=="AD8651" && b["ThreeQuarter"]["drawing"]==a["ThreeQuarter"]["drawing"] &&
        b["Side"]["preview"]!=a["Side"]["preview"] &&
        b["Front"]["guides"].str==digest(path("working/Front.gasguides")).toUpper,"Shared edit ignored overrides");
    run(["preview","v1","working","no-change","Brow","56334A","2166AF","Front","Side","ThreeQuarter"],true);
    run(["restore","v2","v2","wrong"],true);
    run(["restore","v2","v1","v3"]);
    run(["verify","v3"]);
    foreach(name;names) foreach(suffix;["genart","gasguides","gaslook","png"])
        enforce(digest(path("v1/"~name~"."~suffix))==digest(path("v3/"~name~"."~suffix)),"Rollback mismatch");
    run(["expression","v1","alternate"]);
    auto alternate=record("alternate"),front=alternate["views"]["Front"];
    enforce(alternate["changes"]["expressions"].array.length==4 && front["preview"]!=a["Front"]["preview"] &&
        front["guides"]==a["Front"]["guides"] && front["look"]==a["Front"]["look"],"Expression mismatch");
    run(["expression","alternate","bad"],true);
    auto crop=["detail","v1","Front","220","100","260","135","200","eye.png"];
    run(crop);run(crop,true);
    run(["detail","v1","Side","0","0","1800","10","100","bad.png"],true);
    {auto eye=Image(path("eye.png"));eye.size(520,270);}
    run(["planes","v1","1700","p1"]);
    run(["planes","v2","1700","p1"],true);
    run(["check-planes","v2","p1"],true);
    enforce(run(["planes","v2","1700","p2","v1","p1"]).canFind("Rendered 6 plates, reused 14."),"Unexpected plate reuse");
    run(["check-planes","v2","p2"]);
    auto packet=jsonFile(path("p2/Planes.json"));
    auto view=packet["views"]["Front"];
    enforce(packet["character"].str==digest(path("v2/Character.json")).toUpper && view["axis"].get!double==800 &&
        abs((view["ground"].get!double-view["crown"].get!double)*view["metersPerPixel"].get!double-1.7)<1e-6,"Scale");
    foreach(part;families)
    {
        auto plate=view["plates"][part];
        auto file=path("p2/Front-"~part~".png");
        enforce(plate["paths"].integer>0 && digest(file).toUpper==plate["sha256"].str,"Missing "~part);
        auto pic=Image(file);pic.size(1600,1000);
        enforce(!(pic.pixel(0,0)>>24),"Plate alpha");
        bool seen;
        for(uint y=0;y<1000 && !seen;y+=5)
            for(uint x=0;x<1600;x+=5) if(pic.pixel(x,y)>>24){seen=true;break;}
        enforce(seen,"Empty "~part);
    }
    run(["scene","v1","p2","wrong"],true);
    run(["scene","v2","p2","scenes"]);
    run(["scene","v2","p2","scenes"],true);
    auto report=jsonFile(path("scenes/Report.json"));
    enforce(report["source"]==packet["character"] && report["heightMM"].integer==1700,"Scene identity");
    foreach(name;names)
    {
        auto row=report["views"][name];
        enforce(row["pixels"].object.length==16 && row["maxError"].get!double<0.1 &&
            digest(path("scenes/"~name~".glb")).toUpper==row["sha256"].str,"Wrong scene "~name);
        writeln(name," projection error ",row["maxError"].get!double," px");
    }
    change("p1/Planes.json","\"yaw\": 90","\"yaw\": 92");
    run(["check-planes","v1","p1"],true);
    append(path("p2/Side-Hair.png")," ");
    run(["check-planes","v2","p2"],true);
    run(["scene","v2","p2","bad"],true);
    run(["planes","v3","1700","bad","v2","p2"],true);
    change("v3/Character.json","\"objectCount\": 184","\"objectCount\": 182");
    run(["verify","v3"],true);
    append(path("v2/Side.genart")," ");
    run(["verify","v2"],true);
    write(path("working/Front.gaslook"),"invalid");
    run(["capture","Bad","working","bad"],true);
    foreach(name;["bad","no-change","wrong","bad.png"]) enforce(!exists(path(name)),"Unexpected sheet output");
    discard(root);
}
