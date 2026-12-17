// SPDX-License-Identifier: 0BSD
module assistant.scene;

import core.sys.windows.winbase : MoveFileW;
import std.algorithm : max,min,sort;
import std.conv : to;
import std.digest : toHexString;
import std.digest.sha : sha256Of;
import std.exception : enforce;
import std.file : exists,read,write,mkdir,getSize;
import std.json : J=JSONValue,parseJSON;
import std.math : PI,abs,sin,cos,sqrt,pow;
import std.path : buildPath;
import std.utf : toUTF16z;
import std.uuid : randomUUID;

private enum parts=["Whole","Body","Clothes","Hair","Accessories"];
private enum views=["Front","Side","Back","ThreeQuarter"];
private enum directions=[0,90,180,45];
private enum gltf=0x46546c67u, jsonTag=0x4e4f534au, binTag=0x004e4942u;
private string sha(const(ubyte)[] bytes) {return bytes.sha256Of.toHexString.idup;}
private double linear(string s)
{
    double c=s.to!uint(16)/255.0;
    return c<=0.04045?c/12.92:pow((c+0.055)/1.055,2.4);
}
private J swatch(string key,J color)
{
    auto rgb=color["rgb"].str,finish=color["finish"].str;
    enforce(rgb.length==6 && key==rgb~"-"~finish,"Invalid material");
    auto pbr=J.emptyObject;
    pbr["baseColorFactor"]=[linear(rgb[0..2]),linear(rgb[2..4]),linear(rgb[4..6]),1.0];
    pbr["metallicFactor"]=finish=="metal"?1.0:0.0;
    auto mat=J.emptyObject;
    mat["name"]=key;mat["extras"]=color;mat["pbrMetallicRoughness"]=pbr;
    return mat;
}

private struct Scene
{
    J[] nodes,meshes,materials,images,textures,blocks,accessors;
    ubyte[] bin;

    size_t block(const(ubyte)[] data)
    {
        while(bin.length%4) bin~=0;
        auto item=J.emptyObject;
        item["buffer"]=0;item["byteOffset"]=bin.length;item["byteLength"]=data.length;
        blocks~=item;
        bin~=data;
        return blocks.length-1;
    }
    size_t attribute(float[] values,uint stride)
    {
        auto a=J.emptyObject;
        a["bufferView"]=block(cast(ubyte[])values);
        a["componentType"]=5126;a["count"]=values.length/stride;
        a["type"]=stride==3?"VEC3":"VEC2";
        if(stride==3)
        {
            auto low=values[0..3].dup,high=low.dup;
            foreach(i,v;values){low[i%3]=min(low[i%3],v);high[i%3]=max(high[i%3],v);}
            a["min"]=low;a["max"]=high;
        }
        accessors~=a;
        return accessors.length-1;
    }
    void mesh(string name,J primitive,double[] location)
    {
        J item=J.emptyObject;
        item["name"]=name;item["primitives"]=[primitive];
        meshes~=item;
        J node=J.emptyObject;
        node["name"]=name;node["mesh"]=meshes.length-1;node["translation"]=location;
        nodes~=node;
    }
    void plane(string label,string hash,ubyte[] png,size_t position,size_t uv,double offset)
    {
        enforce(sha(png)==hash,"Plate changed while exporting "~label);
        auto image=J.emptyObject;
        image["name"]=label;image["bufferView"]=block(png);image["mimeType"]="image/png";
        images~=image;
        auto texture=J.emptyObject;
        texture["source"]=images.length-1;textures~=texture;
        auto link=J.emptyObject;link["index"]=textures.length-1;
        auto pbr=J.emptyObject;
        pbr["baseColorTexture"]=link;pbr["metallicFactor"]=0;
        auto mat=parseJSON(q"EOS
{"alphaMode":"BLEND","doubleSided":true,"extensions":{"KHR_materials_unlit":{}}}
EOS");
        mat["name"]=label;mat["pbrMetallicRoughness"]=pbr;
        materials~=mat;
        auto attr=J.emptyObject;
        attr["POSITION"]=position;attr["TEXCOORD_0"]=uv;
        auto primitive=J.emptyObject;
        primitive["attributes"]=attr;primitive["material"]=materials.length-1;
        mesh(label,primitive,[offset,0.0,0.0]);
    }

    void save(string file,string name,string source,J view,string folder)
    {
        double w=view["page"][0].get!double,h=view["page"][1].get!double;
        double m=view["metersPerPixel"].get!double,ground=view["ground"].get!double;
        double axis=view["axis"].get!double,angle=view["yaw"].get!double*PI/180;
        double span=max(w,h)*m;
        enforce(w>0 && h>0 && w<=8192 && h<=8192 && axis==w/2 && ground<=h &&
            view["joints"].object.length==16,"Invalid reference dimensions");
        // Y is up in glTF. The common root turns the local page and the camera together.
        auto parent=J.emptyObject;
        parent["name"]=name;parent["rotation"]=[0.0,sin(angle/2),0.0,cos(angle/2)];
        nodes~=parent;
        auto lens=J.emptyObject;
        lens["xmag"]=w*m/2;lens["ymag"]=h*m/2;lens["znear"]=0.001;lens["zfar"]=6*span;
        auto camera=J.emptyObject;
        camera["name"]=name;camera["type"]="orthographic";camera["orthographic"]=lens;
        auto node=J.emptyObject;
        node["name"]=name~" Camera";node["camera"]=0;
        node["translation"]=[0.0,(ground-h/2)*m,2*span];nodes~=node;
        float l=cast(float)(-axis*m),r=-l,t=cast(float)(ground*m),b=cast(float)((ground-h)*m);
        auto pos=attribute([l,b,0,r,b,0,r,t,0,l,b,0,r,t,0,l,t,0],3);
        auto uv=attribute([0,1,1,1,1,0,0,1,1,0,0,0],2);
        foreach(k,part;parts)
        {
            auto path=buildPath(folder,name~"-"~part~".png");
            enforce(getSize(path)<=320UL*1024*1024,"Oversized plate");
            plane(name~" "~part,view["plates"][part]["sha256"].str,cast(ubyte[])read(path),pos,uv,k*1.1*w*m);
        }
        auto joints=view["joints"];
        double[][string] points;
        foreach(key;joints.object.keys.sort)
        {
            auto p=joints[key];
            auto xyz=[(p[0].get!double-axis)*m,(ground-p[1].get!double)*m,0.0];
            points[key]=xyz;
            auto marker=J.emptyObject;
            marker["name"]=key;marker["translation"]=xyz;
            nodes~=marker;
        }
        float[] lines;
        void vertex(double[] xyz){foreach(v;xyz) lines~=cast(float)v;}
        void chain(string[] keys)
        {
            foreach(i;1..keys.length){vertex(points[keys[i-1]]);vertex(points[keys[i]]);}
        }
        chain(["pelvis","waist","neck","head"]);
        foreach(side;["left-","right-"])
        {
            chain(["neck",side~"shoulder",side~"elbow",side~"wrist"]);
            chain(["pelvis",side~"hip",side~"knee",side~"ankle"]);
        }
        lines~=[l,0,0,r,0,0];
        auto attrs=J.emptyObject;attrs["POSITION"]=attribute(lines,3);
        auto prim=J.emptyObject;prim["attributes"]=attrs;prim["mode"]=1;
        mesh("Skeleton and floor",prim,[0.0,0.0,0.0]);
        foreach(key;view["materials"].object.keys.sort) materials~=swatch(key,view["materials"][key]);
        size_t[] children;
        foreach(i;1..nodes.length) children~=i;
        nodes[0]["children"]=children;
        auto doc=parseJSON(q"EOS
{"asset":{"version":"2.0","generator":"Genesis Art Studio"},"scene":0,"scenes":[{"nodes":[0]}],"extensionsUsed":["KHR_materials_unlit"]}
EOS");
        doc["scenes"][0]["name"]=name;
        auto extras=J.emptyObject;extras["source"]=source;extras["page"]=view["page"];
        doc["extras"]=extras;
        doc["nodes"]=nodes;doc["meshes"]=meshes;doc["cameras"]=[camera];
        doc["images"]=images;doc["textures"]=textures;doc["materials"]=materials;
        doc["accessors"]=accessors;doc["bufferViews"]=blocks;
        auto buffer=J.emptyObject;buffer["byteLength"]=bin.length;doc["buffers"]=[buffer];
        auto json=doc.toString;
        while(json.length%4) json~=" ";
        while(bin.length%4) bin~=0;
        auto length=28+json.length+bin.length;
        enforce(length<=uint.max,"GLB exceeds 4 GiB");
        uint[] header=[gltf,2,cast(uint)length,cast(uint)json.length,jsonTag];
        uint[] body=[cast(uint)bin.length,binTag];
        import std.stdio : File;
        auto f=File(file,"wb");
        f.rawWrite(header);f.rawWrite(cast(ubyte[])json);f.rawWrite(body);f.rawWrite(bin);f.close();
    }
}

private J audit(string file,J view,string source,int yaw,double height)
{
    auto data=cast(ubyte[])read(file);
    uint word(size_t pos){enforce(pos+4<=data.length);return *cast(uint*)&data[pos];}
    size_t split=20UL+word(12);
    enforce(word(0)==gltf && word(4)==2 && word(8)==data.length && word(16)==jsonTag &&
        word(split+4)==binTag && split+8+word(split)==data.length,"Invalid GLB chunks");
    auto doc=parseJSON(cast(string)data[20..split]);
    auto bin=data[split+8..$];
    auto nodes=doc["nodes"].array;
    auto lens=doc["cameras"][0]["orthographic"];
    auto camera=nodes[1]["translation"];
    auto rotation=nodes[0]["rotation"];
    enforce(doc["extras"]["source"].str==source && doc["images"].array.length==5 &&
        nodes.length==24 && view["yaw"].get!int==yaw &&
        abs(rotation[1].get!double-sin(yaw*PI/360))<1e-6 && abs(rotation[3].get!double-cos(yaw*PI/360))<1e-6,
        "Incorrect camera orientation or scene identity");
    auto w=view["page"][0].get!double,h=view["page"][1].get!double;
    auto ground=view["ground"].get!double;
    double error=0;
    double[] back(double x,double y,double px,double py)
    {
        double depth=camera[2].get!double;
        enforce(depth>lens["znear"].get!double && depth<lens["zfar"].get!double,"Clipped guide");
        auto a=(1+(x-camera[0].get!double)/lens["xmag"].get!double)*w/2;
        auto b=(1-(y-camera[1].get!double)/lens["ymag"].get!double)*h/2;
        error=max(error,sqrt((a-px)*(a-px)+(b-py)*(b-py)));
        return [a,b];
    }
    ubyte[] block(J index)
    {
        auto b=doc["bufferViews"][index.get!size_t];
        auto offset=b["byteOffset"].get!size_t,len=b["byteLength"].get!size_t;
        enforce(offset<=bin.length && len<=bin.length-offset,"Invalid GLB buffer range");
        return bin[offset..offset+len];
    }
    float[] geometry(size_t i)
    {
        auto p=doc["meshes"][nodes[i]["mesh"].get!size_t]["primitives"][0];
        auto a=doc["accessors"][p["attributes"]["POSITION"].get!size_t];
        return cast(float[])block(a["bufferView"]);
    }
    back(0,height,w/2,view["crown"].get!double);
    foreach(i,part;parts)
    {
        enforce(sha(block(doc["images"][i]["bufferView"]))==view["plates"][part]["sha256"].str,"Damaged plate");
        auto corners=geometry(2+i);
        // Local coordinates remove the display offset for the four separate parts.
        back(corners[0],corners[1],0,h);back(corners[6],corners[7],w,0);
        back(corners[3],corners[4],w,h);back(corners[15],corners[16],0,0);
    }
    J recovered=J.emptyObject;
    foreach(node;nodes[7..23])
    {
        auto key=node["name"].str;
        auto xy=view["joints"][key],p=node["translation"];
        recovered[key]=back(p[0].get!double,p[1].get!double,xy[0].get!double,xy[1].get!double);
    }
    auto lines=geometry(23);
    enforce(lines.length==96 && lines[$-5]==0 && lines[$-2]==0,"Invalid skeleton");
    back(lines[$-6],0,0,ground);back(lines[$-3],0,w,ground);
    foreach(mat;doc["materials"].array[5..$])
        enforce(mat["extras"]==view["materials"][mat["name"].str],"Incorrect swatch");
    enforce(error<0.1,"Projection error exceeds 0.1 px");
    J result=J.emptyObject;
    result["pixels"]=recovered;result["maxError"]=error;result["sha256"]=sha(data);
    return result;
}

void exportScenes(J packet,string folder,string destination)
{
    enforce(!exists(destination),"Choose a new scene folder.");
    auto stage=destination~".partial-"~randomUUID().toString;
    mkdir(stage);
    string source=packet["character"].str;
    auto report=J.emptyObject,results=J.emptyObject;
    report["source"]=source;report["heightMM"]=packet["heightMM"];
    foreach(i,name;views)
    {
        auto file=buildPath(stage,name~".glb");
        auto view=packet["views"][name];
        Scene scene;
        scene.save(file,name,source,view,folder);
        results[name]=audit(file,view,source,directions[i],packet["heightMM"].get!double/1000);
    }
    report["views"]=results;
    write(buildPath(stage,"Report.json"),report.toPrettyString~"\n");
    enforce(MoveFileW(stage.toUTF16z,destination.toUTF16z),"Cannot install scenes.");
}
