// SPDX-License-Identifier: 0BSD
module assistant.review;

import assistant.catalog;
import studio.document : Document;
import studio.curves : Stroke, Finish, finishKeys, Mask, Blend;
import std.algorithm : min, max, canFind;
import std.conv : to;
import std.utf : toUTF8;

private uint value(J j) { return j.get!uint; }

// One book per server, accessed by its single worker. No global document,
// external path, persistent permissions or artwork is shared between clients.
struct Scene
{
    Document* drawing;
    ubyte[] pixels;
    J pose;
    uint revision, ticket;
    uint[uint] index;
    bool[uint] protectedPaths;

    void indexPaths()
    {
        foreach (i, ref s; drawing.content()) index[s.id] = cast(uint)i;
    }

    J overview()
    {
        uint visible, conditional, locked, lights;
        auto materials = obj();
        foreach (ref s; drawing.content())
        {
            if (s.frozen) ++locked;
            if (s.invisible) continue;
            ++visible;
            if (composited(s)) ++conditional;
            if (s.lighting.material == Finish.none) continue;
            ++lights;
            auto key = finishKeys[s.lighting.material];
            materials[key] = value(materials.field(key,J(0)))+1;
        }
        uint occupied, fringe;
        for (size_t i = 3; i < pixels.length; i += 4)
        {
            if (pixels[i]) ++occupied;
            if (pixels[i] && pixels[i] != 255) ++fringe;
        }
        return obj("revision",revision,"poseRevision",pose["poseRevision"],"canvas",pose["canvas"],
            "objects",drawing.count,"enabled",visible,"locked",locked,"layerEffects",conditional,
            "lit",lights,"materials",materials,"grid",128,"occupied",occupied,"partial",fringe,
            "joints",pose["joints"].object.length,"protected",protectedPaths.length);
    }
}

private bool composited(ref const Stroke s)
{
    return s.maskFor || s.layerMask != Mask.none || s.clipBase ||
           s.layerOpacity < 100 || s.layerBlend != Blend.normal;
}

// Report the conservative control hull, including Bezier handles, rather
// than treating overlapping boxes as proof of visible contact.
private J region(ref const Stroke s)
{
    import studio.view : Point;
    double x = double.max, y = double.max, r = -double.max, b = -double.max;
    void include(Point p)
    {
        x = min(x,p.x); y = min(y,p.y); r = max(r,p.x); b = max(b,p.y);
    }
    if (s.closed) foreach (ref knot; s.loop.nodes[0..s.loop.count])
    { include(knot.anchor); include(knot.incoming); include(knot.outgoing); }
    else { include(s.a); include(s.h1); include(s.h2); include(s.b); }
    const pad = s.style.paint.outline ? s.style.width : 0;
    return J([x-pad,y-pad,r+pad,b+pad]);
}

private bool sameShape(ref const Stroke a, ref const Stroke b)
{
    if (a.loop.count != b.loop.count) return false;
    if (!a.closed) return a.a == b.a && a.b == b.b && a.h1 == b.h1 && a.h2 == b.h2;
    foreach (i; 0 .. a.loop.count) if (a.loop.nodes[i] != b.loop.nodes[i]) return false;
    return true;
}

private J differences(ref Scene a, ref Scene b)
{
    uint intersection, unionCount, color, support;
    uint x = 128, y = 128, r, bottom;
    foreach (uint i; 0 .. 128*128)
    {
        auto p = a.pixels[4*i..4*i+4], q = b.pixels[4*i..4*i+4];
        if (!p[3] && !q[3]) continue;
        if (p[3] >= 128 && q[3] >= 128) ++intersection;
        if (p[3] >= 128 || q[3] >= 128) ++unionCount;
        if ((p[3] >= 128) != (q[3] >= 128)) ++support;
        if (p == q) continue;
        ++color;
        x = min(x,i%128); y = min(y,i/128);
        r = max(r,i%128+1); bottom = max(bottom,i/128+1);
    }
    const page = b.drawing.layers.page;
    const scale = max(page.width,page.height)/128.0;
    return obj("changedCells",color,"silhouetteCells",support,
        "silhouetteIoU",unionCount ? J(cast(double)intersection/unionCount) : J.init,
        "region",color ? J([x*scale,y*scale,min(r*scale,cast(double)page.width),
            min(bottom*scale,cast(double)page.height)]) : J.init,
        "confidence","sampled","uncertainty","128-square fit at alpha 128. Background paint can hide outlines and small changes.");
}

private J anatomy(J before, J after)
{
    string[] moved, fields;
    foreach (key; ["head","neck","pelvis","waist","left-shoulder","right-shoulder","left-elbow","right-elbow",
                   "left-wrist","right-wrist","left-hip","right-hip","left-knee","right-knee","left-ankle","right-ankle"])
        if (before["joints"].field(key) != after["joints"].field(key)) moved ~= key;
    foreach (name; ["proportions","headGuide","feet","forms","palms","bends"])
        if (before[name] != after[name]) fields ~= name;
    string[] hands;
    foreach (side; ["left","right"])
    {
        auto palm(J pose)
        {
            auto both = pose["palms"];
            return both.type == Kind.object ? both.field(side) : J.init;
        }
        auto first = palm(before), last = palm(after);
        if (first == last) continue;
        foreach (name; ["bases","fingers","fingerBends","projection"])
            if (first.type != Kind.object || last.type != Kind.object || first.field(name) != last.field(name))
                hands ~= side ~ "." ~ name;
    }
    return obj("moved",moved,"changed",fields,"hands",hands,
               "confidence","guide only","uncertainty","Does not infer anatomy from pixels.");
}

final class SceneBook
{
    private Scene[4] slots;
    private uint serial;

    private ref Scene lookup(uint ticket)
    {
        auto saved = &slots[ticket%slots.length];
        check(ticket && saved.ticket == ticket,"Reference expired. Capture a new scene in this client.");
        return *saved;
    }

    void checkProposal(J args)
    {
        if (!args.has("reference")) return;
        auto saved = &lookup(value(args["reference"]));
        foreach (item; args["allowedIds"].array)
        {
            const id = value(item);
            check(id in saved.index && !(id in saved.protectedPaths),
                  "Protected or unknown path. Inspect the reference and narrow allowedIds.");
        }
    }

    J inspect(Scene now, J args)
    {
        now.indexPaths();
        const action = args["action"].str;
        check((action == "compare") == args.has("reference"),"Supply a reference only for compare.");
        check(action == "compare" || !args.has("offset"),"Only comparisons have pages.");
        check(action == "capture" || !args.has("protect"),"Set protected IDs when capturing.");
        if (action == "inspect") return now.overview();
        if (action == "capture")
        {
            if (args.has("protect")) foreach (item; args["protect"].array)
            {
                const id = value(item);
                check(id in now.index && !(id in now.protectedPaths),"Unknown or repeated protected ID.");
                now.protectedPaths[id] = true;
            }
            if (!++serial) ++serial;
            now.ticket = serial;
            slots[serial%slots.length] = now;
            auto summary = now.overview();
            summary["reference"] = serial;
            return summary;
        }
        auto old = &lookup(value(args["reference"]));
        check(now.drawing.layers.page == old.drawing.layers.page,"Compare equal-size pages only.");
        const first = value(args.field("offset",J(0)));
        J[] rows;
        uint total, guarded, moved;
        uint[] previousOrder, currentOrder;
        foreach (ref s; old.drawing.content()) if (s.id in now.index) previousOrder ~= s.id;
        foreach (ref s; now.drawing.content()) if (s.id in old.index) currentOrder ~= s.id;
        bool[uint] shifted;
        foreach (i,id; currentOrder) if (id != previousOrder[i]) shifted[id] = true;
        void note(uint id, const(Stroke)* a, const(Stroke)* b)
        {
            const protectedPath = (id in old.protectedPaths) !is null;
            if (protectedPath) ++guarded;
            if (total++ < first || rows.length >= 24) return;
            auto s = b ? b : a;
            string[] changes;
            if (!a || !b) changes ~= a ? "removed" : "added";
            else
            {
                if (!sameShape(*a,*b)) changes ~= "geometry";
                if (a.style != b.style || a.gradient != b.gradient || a.dynamics != b.dynamics ||
                    a.taperFrom != b.taperFrom || a.taperTo != b.taperTo || a.pressure != b.pressure)
                    changes ~= "appearance";
                if (a.lighting.material != b.lighting.material) changes ~= "material";
                if (a.lighting.angle != b.lighting.angle) changes ~= "direction";
                if (a.lighting != b.lighting) changes ~= "light";
                if (a.component != b.component) changes ~= "attachment";
                if (a.name != b.name || a.group != b.group || a.coat != b.coat) changes ~= "identity";
                if (a.layer != b.layer || a.maskFor != b.maskFor || a.layerMask != b.layerMask ||
                    a.layerBlend != b.layerBlend || a.layerOpacity != b.layerOpacity ||
                    a.clipBase != b.clipBase || a.layerHidden != b.layerHidden || a.hidden != b.hidden)
                    changes ~= "composition";
                if (a.locked != b.locked || a.layerLocked != b.layerLocked) changes ~= "locks";
                if (id in shifted) changes ~= "order";
                if (!changes.length) changes ~= "record";
            }
            auto evidence(const(Stroke)* p)
            {
                if (!p) return J.init;
                return obj("region",region(*p),"layer",p.layer,"hidden",p.invisible,
                    "material",finishKeys[p.lighting.material],"angle",p.lighting.angle,
                    "maskFor",p.maskFor,"clipBase",p.clipBase,"layerEffects",composited(*p));
            }
            rows ~= obj("id",id,"name",s.label.toUTF8,"protected",protectedPath,
                "priority",protectedPath ? "guard" : "review","changes",changes,
                "before",evidence(a),"after",evidence(b),"confidence","record",
                "uncertainty",s.invisible || composited(*s) ? "Hidden or composited. Inspect isolated paths." :
                    "Visibility and intent require a pixel check.");
        }
        // Keep protected findings on the first pages. Insertion without a
        // change in relative order must not flag every subsequent path.
        foreach (important; [true,false])
        {
            foreach (ref s; old.drawing.content())
            {
                if (important != ((s.id in old.protectedPaths) !is null)) continue;
                auto i = s.id in now.index;
                if (!i) note(s.id,&s,null);
                else
                {
                    auto t = &now.drawing.items[*i];
                    if (s.id in shifted || !s.equivalent(*t)) note(s.id,&s,t);
                }
            }
        }
        foreach (ref s; now.drawing.content()) if (!(s.id in old.index)) note(s.id,null,&s);
        check(!first || first < total,"Comparison offset outside the result.");
        auto result = now.overview();
        result["protected"] = old.protectedPaths.length;
        result["reference"] = old.ticket;
        result["fromRevision"] = old.revision;
        result["protectedChanges"] = guarded;
        result["total"] = total;
        result["findings"] = rows;
        result["nextOffset"] = first+rows.length < total ? J(first+rows.length) : J.init;
        result["layersChanged"] = old.drawing.layers != now.drawing.layers;
        result["pixels"] = differences(*old,now);
        result["anatomy"] = anatomy(old.pose,now.pose);
        return result;
    }
}
