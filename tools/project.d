// SPDX-License-Identifier: 0BSD
module tools.project;

import tools.buildcore;
import tools.exports : Image;
import std.algorithm : canFind;
import std.exception : enforce;
import std.file : dirEntries,SpanMode,read;
import std.path : extension,stripExtension;
import std.string : startsWith,endsWith,replace,splitLines,toLower;
import std.conv : to;
import std.json : J=JSONValue;

private void example(string path,J record)
{
    const fmt=extension(path)[1..$];
    enforce(record["format"].str==fmt,"Incorrect artwork format for "~path);
    auto inputs=strings(record["inputs"]);
    if (fmt=="png" && path.startsWith("docs/"))
    {
        const magic=cast(ubyte[])read(path,8);
        const source=path=="docs/Studio-289-Block.png" ? "tests/desktop_tests.d" :
            "Neri.gaspaint revision 1216 (private editable original, owner-approved screenshot only)";
        enforce(magic==[137,80,78,71,13,10,26,10] && inputs.length && inputs[0]==source &&
            record["sha256"].str==digest(path),"Wrong capture, format or origin in "~path);
        auto image=Image(path);
        image.size(record["width"].integer.to!uint,record["height"].integer.to!uint);
    }
    else if (fmt=="jpg")
    {
        auto drawing=path.startsWith("docs/Studio-040") || path=="docs/Studio-099-Values.jpg"?
            "art/orbit-001/Amber-Orbit.genart":path.startsWith("docs/Studio-099-")?
            "art/eye-001/Lagoon-Variants.genart":path.endsWith("-Mira.jpg")?"art/mira-001/Mira.genart":
            path.endsWith("-Portrait.jpg")?"art/mira-001/Mira-Portrait.genart":"art/eye-001/Lagoon-Prism.genart";
        const magic=cast(ubyte[])read(path,3);
        enforce(magic==[255,216,255] && inputs[0]==drawing,"Wrong screenshot source or format in "~path);
        auto image=Image(path);
        image.size(record["width"].integer.to!uint,record["height"].integer.to!uint);
    }
    else if (fmt=="genart")
    {
        auto v=path.startsWith("art/mira-001/")?18:path.endsWith("Variants.genart")||path.endsWith("Orbit.genart")?15:
            path.endsWith("Prism.genart")?6:path.endsWith("Gradient.genart")?5:1;
        enforce(textOf(path).splitLines[0]=="GenesisArtStudio "~v.to!string,"Unexpected drawing format in "~path);
    }
    else if (fmt=="gasguides")
        enforce(textOf(path).splitLines[0]=="GenesisArtStudioGuides 4","Expected guide layout format 4");
    else if (fmt=="gaslook")
        enforce(textOf(path).splitLines[0]=="GenesisArtStudioVariants 1" &&
            inputs[0]=="art/eye-001/Lagoon-Variants.genart","Invalid saved expression");
    else if (path=="art/eye-001/Lagoon-pair.png")
        enforce(inputs.length>=2 && inputs[0..2]==["art/eye-001/Lagoon-A.genart","art/eye-001/Lagoon-B.genart"],"Incorrect proof inputs");
    else enforce((fmt=="png"||fmt=="svg") && inputs[0]==stripExtension(path)~".genart","Missing editable example for "~path);
}

string checksums(bool update)
{
    auto manifest=jsonFile("PROVENANCE.json");
    enforce(manifest["schema"].integer==2 && manifest["spdx"].str=="0BSD AND CC0-1.0","Unexpected rights schema");
    bool[string] paths;
    void collect(string folder)
    {
        foreach(entry;dirEntries(folder,SpanMode.shallow,false))
        {
            auto path=entry.name.replace("\\","/");
            if(path.startsWith("./")) path=path[2..$];
            if(path==".git"||path=="build") continue;
            enforce(!entry.isSymlink,"Unexpected link "~path);
            if(entry.isDir) collect(path);
            else paths[path]=true;
        }
    }
    collect(".");
    import std.file : thisExePath;
    import std.path : dirName,baseName;
    auto host=thisExePath();
    if(dirName(host)==absolute(".") && baseName(host)=="check.exe")
    {
        paths.remove("check.exe");
        paths.remove("check.obj");
    }
    if(update) paths["SHA256SUMS"]=true;
    string result="# SPDX-License-Identifier: 0BSD\n";
    foreach(item;manifest["files"].array)
    {
        auto path=item["path"].str;
        enforce(paths.remove(path),"Missing or duplicate path "~path);
        enforce([".gitignore",".gitattributes","LICENSE","LICENSE-CC0","PROVENANCE.json","SHA256SUMS",
            ".github/workflows/windows-release.yml"].canFind(path) ||
            [".d",".md",".genart",".png",".jpg",".svg",".gasguides",".gaslook"].canFind(extension(path)),
            "Only D implementation files and registered project data are supported. Review "~path);
        auto spdx=path.endsWith(".d",".yml")||path=="LICENSE"?"0BSD":"CC0-1.0";
        enforce(item["creator"].str.length && item["created"].str.length && item["source"].str.length &&
            item["inputs"].array.length && item["spdx"].str==spdx,"Missing origin or incorrect terms for "~path);
        if(path=="SHA256SUMS") continue;
        const hash=digest(path);
        if(path=="LICENSE"||path=="LICENSE-CC0")
            enforce(hash==item[path=="LICENSE"?"sha256":"upstream_sha256"].str.toLower,"Changed license "~path);
        else if(path.startsWith("art/")||path.endsWith(".jpg",".png")) example(path,item);
        else if(path!="PROVENANCE.json")
        {
            auto marker="SPDX-License-Identifier: "~spdx;
            enforce(textOf(path).splitLines[0].endsWith(marker,marker~" -->"),"Missing rights identifier in "~path);
        }
        result~=hash~"  "~path~"\n";
    }
    enforce(!paths.length,"Unregistered files "~paths.keys.to!string);
    if(!update) enforce(textOf("SHA256SUMS")==result,"Checksum mismatch. Review the changes before refreshing hashes.");
    return result;
}
