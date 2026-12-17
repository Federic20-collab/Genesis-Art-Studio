// SPDX-License-Identifier: 0BSD
module tools.exports;

import tools.buildcore;
import std.exception : enforce;
import std.utf : toUTF16z;
import std.conv : to;
import std.file : read,write,copy,exists;
import std.stdio : writeln;
import std.string;
import std.algorithm : canFind;
import std.json : J=JSONValue,parseJSON;
import std.regex;

pragma(lib,"gdiplus.lib");
private extern(Windows)
{
    struct Options { uint api=1; void* debugProc; int background,codecs; }
    int GdiplusStartup(size_t*,Options*,void*);
    void GdiplusShutdown(size_t);
    int GdipCreateBitmapFromFile(const(wchar)*,void**);
    int GdipGetImageWidth(void*,uint*);
    int GdipGetImageHeight(void*,uint*);
    int GdipBitmapGetPixel(void*,uint,uint,uint*);
    int GdipDisposeImage(void*);
}
private size_t token;
void startImages()
{
    Options opts;
    enforce(!GdiplusStartup(&token,&opts,null),"Cannot initialize Windows image reader.");
}
void stopImages(){ GdiplusShutdown(token); }

struct Image
{
    private void* handle;
    string name;
    uint width,height;
    @disable this(this);
    this(string path)
    {
        name=path;
        enforce(!GdipCreateBitmapFromFile(path.toUTF16z,&handle) &&
            !GdipGetImageWidth(handle,&width) && !GdipGetImageHeight(handle,&height),"Cannot read "~path);
    }
    ~this(){ if(handle) GdipDisposeImage(handle); }
    uint pixel(uint x,uint y)
    {
        uint p;
        enforce(!GdipBitmapGetPixel(handle,x,y,&p),"Pixel out of bounds in "~name);
        return p;
    }
    void size(uint w,uint h)
    {
        enforce(width==w && height==h,"Wrong dimensions in "~name);
    }
}

// Frozen from the verified 0.286.0 document suite. Each SVG comparison covers
// the entire serialized XML including escaping, geometry, masks and gradients.
private enum svgBaseline=q"EOS
4209af70bf2ed84c04691014be413d7f0c8dcf4ebc7864db720ed0791d07cbcf phase004-test.svg
417d3451bd0096fee2a9686f68158cc256ab3a0d8b45413ebbcd01d2aaac3a5c phase016-alpha.svg
01950ae6cafbd046314f46d4d29e1822d0ad332ece9132036ef6dba9199dca96 phase017-gradient.svg
a1febfecfeb8e31dab90a30e978f3a532823defee9a139f21909ca4114a7b1be phase018-stops.svg
a14ef34ae2d5db2ca8f37284d993e30751c827476e474fff41f1924df6ab33fe phase023-coats.svg
46d54a56cc91f7c65849b7e810ec1445b7a42bb300c916839526c1e279d07483 phase032-layers.svg
43a0b80145b02530ed421672f483c21100e52b06ce8ee28a352c44b1383a6116 phase033-blends.svg
559b6b1c41c528534212fccf20d55c483f5f1e91b1b7a8a39ca5dc22ec9a4774 phase034-masks.svg
97e471dbefbff15ce82bb29516fec994626cf13c279dd5da18f67e68a1a9563b phase035-masks.svg
fbda20bff5e26073f3caf87e8c96da5e9229330264ea88876b0922e873b50f41 phase041-portrait.svg
7db67c96c4847cfbeaace1e9a0509c66d6255fecb1fdb68573742514f46e6617 phase042-edge.svg
EOS";

// File, width, height, then x,y,ARGB from the unmodified export fixture.
private enum pixels=q"EOS
phase004-test.png 1600 1000 0,0,00000000 900,500,00000000 500,400,FF77C8F2 650,450,FF1B1B25
phase010-alpha.png 800 400 0,0,00000000 600,100,FF77C8F2
phase010-white.png 800 500 0,0,FFFFFFFF 250,200,FF77C8F2
phase016-alpha.png 1600 1000 200,200,80FF0000 350,300,C05500AA 605,300,4000FF00 400,650,66000000
phase017-crop.png 600 600 300,200,FF7F0080
phase017-gradient.png 1600 1000 125,200,FFFF0000 250,200,FF7E0080 380,200,FF0000FF 700,300,80FDFDFD 775,300,807D7D7D 700,470,80000000
phase018-crop.png 600 600 300,200,7F00FC00
phase018-stops.png 1600 1000 200,200,BE7E8000 250,200,7E00FC00 745,300,40FF00FF 812,300,7F00FCFC 380,200,00000000 870,300,00000000
phase023-coats.png 1600 1000 150,200,80FF0000 200,200,80FF0000 500,200,C0FF0000 800,200,A0FF0000
phase023-zoom.png 300 300 150,150,FFFF7F7F 10,150,FFFF7F7F
phase032-crop.png 200 200 100,100,800000FF
phase032-layers.png 1600 1000 150,700,80FF0000 350,700,800000FF 200,200,40FF0000 500,200,60FF0000 870,720,FF1B1B25
phase033-blends.png 1600 1000 350,300,FF202020 650,300,FFA0A0FF 250,500,FF4080FF 950,300,00000000
phase033-paper.png 400 700 300,200,FF77778F 300,600,FF9FBFFF
phase034-crop.png 1000 400 140,140,FFFF7F7F 930,140,FFFFFFFF
phase034-masks.png 1600 1000 470,470,80FF0000 100,470,FF00FF00 880,470,00000000
phase035-masks.png 1600 1000 440,320,7F0000FE 730,320,FFFF0000 930,320,00000000
phase035-paper.png 400 400 80,240,FF8080FF
phase041-portrait.png 1000 1600 900,1500,FF184B92 1,1599,00000000
phase042-edge.png 1537 911 1536,910,FF184B92 0,0,00000000
phase045-mask.png 800 800 135,300,FF4E92C9 90,300,00000000 135,75,00000000 200,300,FF2F6AAA
phase045-square.png 80 80 40,14,00000000 40,65,00000000 40,15,FF184B92 40,64,FF184B92 40,27,00000000 40,39,FF184B92 40,40,FF184B92 40,38,40174B93 40,41,40174B93
phase045-wide.png 400 200 79,100,00000000 80,100,FF184B92 399,100,FF184B92 200,94,00000000 200,95,FF184B92 200,104,FF184B92 200,105,00000000
phase046-blends.png 1600 1000 350,300,FF77778F 650,300,FF7090FF 950,300,FFFFFFFF
phase046-mask.png 800 800 135,75,FFFFFFFF 90,300,FFFFFFFF 135,300,FF4E92C9 200,300,FF2F6AAA
phase048-full-bleed.png 64 48 63,47,FF184B92
phase048-one.png 1 1 0,0,FF184B92
phase048-trim.png 44 31 0,0,01000000 13,5,FFFFFFFF 38,23,00000000
phase049-edge.png 1 1 0,0,FF184B92
phase052-edge.png 4 4 3,3,FF184B92
phase053-height.png 151 101 0,0,FFFFFFFF
phase053-mask.png 270 180 29,105,00000000 30,105,FF5FA9DA 165,105,FF4A8CC4
phase053-width.png 137 92 68,0,00000000 68,55,FF184B92
EOS";

private void compareOutput(string dir)
{
    foreach(line;svgBaseline.splitLines)
    {
        auto parts=line.split;
        enforce(digest(dir~parts[1])==parts[0],"Changed SVG "~parts[1]);
    }
    foreach(line;pixels.splitLines)
    {
        auto parts=line.split;
        auto image=Image(dir~parts[0]);
        image.size(parts[1].to!uint,parts[2].to!uint);
        foreach(point;parts[3..$])
        {
            auto p=point.split(",");
            enforce(image.pixel(p[0].to!uint,p[1].to!uint)==p[2].to!uint(16),
                "Changed pixel in "~parts[0]~" at "~point);
        }
    }
    auto page=Image(dir~"phase004-test.png");
    bool soft;
    foreach(y;250..281)
    {
        uint a=page.pixel(350,y)>>24;
        if(a>0 && a<255) soft=true;
    }
    enforce(soft,"Missing antialiased edge");
}

private void comparePaper(string dir,string prefix,uint scale)
{
    import std.math : abs;
    const square=scale==0;
    auto clear=Image(dir~prefix~(square?"045-square.png":"-crop.png"));
    auto white=Image(dir~prefix~(square?"046-square.png":"-white.png"));
    clear.size(square?80:91*scale,square?80:61*scale);
    white.size(clear.width,clear.height);
    foreach(y;0..clear.height)
    foreach(x;0..clear.width)
    {
        auto p=clear.pixel(x,y),q=white.pixel(x,y);
        int a=p>>24;
        enforce(q>>24==255,"Unexpected transparency on paper");
        if(!square)
        {
            int expected=scale==2 ? (y>=69 && y<79?255:0) :
                (y==34||y==39?128:y>34 && y<39?255:0);
            enforce(abs(a-expected)<=(scale==1?1:0) && (expected || q==uint.max) &&
                (expected!=255 || p==q),"Wrong regional stroke coverage");
        }
        foreach(shift;[0,8,16])
            enforce(abs(((q>>shift)&255)-(255.0-a+((p>>shift)&255)*a/255.0))<=2,
                "Channel mismatch in white export");
    }
    if(!square)
    {
        auto mask=Image(dir~prefix~"-mask.png");
        mask.size(180*scale,120*scale);
        enforce(!(mask.pixel(20*scale-1,70*scale)>>24) && (mask.pixel(20*scale,70*scale)>>24)==255 &&
            mask.pixel(20*scale,70*scale)!=mask.pixel(110*scale,70*scale),"Masked region changed");
    }
}

private void trimCheck(string dir,string full,string trimmed)
{
    import std.algorithm : min,max;
    auto source=Image(dir~"phase"~full~".png");
    auto crop=Image(dir~"phase"~trimmed~".png");
    uint left=source.width,top=source.height,right,bottom;
    foreach(y;0..source.height)
    foreach(x;0..source.width)
    {
        if(!(source.pixel(x,y)>>24)) continue;
        left=min(x,left);top=min(y,top);right=max(x,right);bottom=max(y,bottom);
    }
    enforce(left<=right && top<=bottom,"Empty source");
    crop.size(right-left+1,bottom-top+1);
    foreach(y;0..crop.height)
    foreach(x;0..crop.width)
        enforce(crop.pixel(x,y)==source.pixel(x+left,y+top),"Trim mismatch "~trimmed);
}

// Fixed geometry and material definitions for the three-view and four-plane
// fixtures. Keep changing version strings out of the golden files.
private enum geometry=q"EOS
phase086-views.zip Views.json 2B48759FF8CEEEB4C754C0B2D436C2AFDA2A9F97D2B8FD2F7492757DC6901EC4
phase086-views.zip Layout.gasguides 73A9678CDE15F3219ECAC81EA7EE76B40BCEDC9506EFA558755044DEF41E3620
phase087-planes.zip Views.json A1D659A107F4884DBB7C25729D854AEB282C37533A92C955FD36237D21381074
phase087-planes.zip Layout.gasguides 175CC046076F04B7ED972D9947AAB147C6739A36B8CA8D199160BD00B4E298C5
phase087-planes.zip References.mtl 7476D20EE93C3259B5F610AF866E7A6FA95492ED0F00CF80618B4E345E9CDF4F
phase087-planes.zip References.obj 041E6F6BA6F5C930B630637B18AC8196E9478B412CD04B44C0AA83BF49740F08
phase087-planes.zip Landmarks.obj 035BEFD013B29FAB3DB9DAAF17B47629096622768603A96DE5C31E52D792430A
EOS";
private void packageCheck(string dir,string file,bool planes)
{
    import std.zip : ZipArchive;
    import std.digest.sha : sha256Of;
    import std.digest : toHexString;
    import std.math : abs;
    auto raw=cast(ubyte[])read(dir~file);
    auto zip=new ZipArchive(raw);
    ubyte[][string] entries;
    string[] names;
    foreach(entry;zip.directory)
    {
        enforce(!(entry.name in entries) && !matchFirst(entry.name,regex(r"^[A-Za-z-]+\.[A-Za-z]+$")).empty,"Invalid entry");
        zip.expand(entry);
        entries[entry.name]=entry.expandedData.dup;
    }
    // Phobos indexes members by name. Read central records in storage order too.
    enforce(raw.length>=22 && raw[$-22..$-18]==[80,75,5,6],"ZIP end record");
    size_t pos=*cast(uint*)&raw[$-6];
    while(pos<raw.length-22)
    {
        enforce(pos+46<=raw.length && raw[pos..pos+4]==[80,75,1,2],"ZIP directory");
        auto n=*cast(ushort*)&raw[pos+28];
        auto extra=*cast(ushort*)&raw[pos+30];
        auto comment=*cast(ushort*)&raw[pos+32];
        enforce(pos+46+n<=raw.length,"ZIP name");
        names~=cast(string)raw[pos+46..pos+46+n];
        pos+=46+n+extra+comment;
    }
    enforce(names.length==(planes?10:6) && names[$-1]=="Origin.json","Incorrect archive layout");
    auto origin=parseJSON(cast(string)entries["Origin.json"]);
    enforce(origin.object.length==6 && origin["version"].integer==1 &&
        origin["generator"].str=="Genesis Art Studio" &&
        !matchFirst(origin["generatorVersion"].str,regex(r"^\d+\.\d+\.\d+$")).empty &&
        origin["kind"].str==(planes?"reference-planes":"figure-views") &&
        origin["artworkLicense"].str=="NOASSERTION" &&
        origin["files"].array.length==names.length-1,"Invalid origin manifest");
    foreach(i,row;origin["files"].array)
    {
        auto data=entries[names[i]];
        enforce(row.object.length==3 && row["file"].str==names[i] && row["bytes"].integer==data.length &&
            row["sha256"].str==data.sha256Of.toHexString.idup.toLower,"Origin mismatch "~names[i]);
    }
    foreach(line;geometry.splitLines)
    {
        auto parts=line.split;
        if(parts[0]==file)
            enforce(entries[parts[1]].sha256Of.toHexString[]==parts[2],"Changed layout, landmarks or model in "~parts[1]);
    }
    auto views=parseJSON(cast(string)entries["Views.json"])["views"].array;
    foreach(i,view;views)
    {
        string leaf=view["file"].str;
        auto width=view["width"].integer.to!uint;
        auto left=view["x"].integer.to!uint;
        enforce(leaf==names[i] && abs(left+view["axisX"].get!double-103*(i+0.5)/views.length)<1e-5,
            "Fractional view alignment");
        write(dir~leaf,entries[leaf]);
        auto image=Image(dir~leaf);
        image.size(width,67);
        if(planes) continue;
        enforce(!(image.pixel(2,2)>>24),"Nontransparent margin");
        foreach(x;0..width)
        {
            uint at=left+x;
            enforce((at>=32 && at<36)==((image.pixel(x,22)>>16)==0xffec) &&
                (at>=68 && at<70)==((image.pixel(x,32)&0xff0000ff)==0xff000092),"Boundary pixels");
        }
    }
}

void documents(string exe)
{
    auto root=fresh("document");
    auto dir=root~"/";
    invoke([exe],root);
    compareOutput(dir);
    comparePaper(dir,"phase",0);
    comparePaper(dir,"phase049",1);
    comparePaper(dir,"phase052",2);
    trimCheck(dir,"048-full","048-trim");
    trimCheck(dir,"045-square","048-square");
    trimCheck(dir,"045-mask","048-mask");
    trimCheck(dir,"048-blends","048-blends-trim");
    trimCheck(dir,"049-crop","049-trim");
    trimCheck(dir,"052-crop","052-trim");
    trimCheck(dir,"053-width","053-trim");
    packageCheck(dir,"phase086-views.zip",false);
    packageCheck(dir,"phase087-planes.zip",true);
    discard(root);
    writeln("PASS  Document formats, SVG, transparent and white PNG, trim, regions, planes, landmarks and SHA-256");
}
