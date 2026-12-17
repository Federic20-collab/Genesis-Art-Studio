// SPDX-License-Identifier: 0BSD
module assistant.tools;

import assistant.catalog;
import assistant.review;
import studio.pose : contactFields, shapeFields, thumbFields, fingerBendFields, fingerFields, baseFields, palmKeys, palmFields, HeadSample, featureKeys, headKeys, formKeys, fieldKeys, measureKeys, FootAction, footKeys, contactKeys, Joint, jointKeys, jointCount, PoseEditor, Pose, JointPoint, hinge, limbCount, bendDegrees, bendSide;
import studio.document : Document, parse, profiles, Reader, readLayers;
import studio.layers : LayerStack;
import studio.curves : Attachment, attachmentKeys, Finish, Lighting, finishKeys, lightFields, Dynamics, ObjectName, Stroke, FillKind, Blend, Mask, blendNames, maskNames, maxCurves;
import studio.view : Point, Page, PageRegion, RegionScale, maxPageEdge, FigureGuides, Landmarks, FaceGuides;
import std.algorithm : canFind, min, max;
import std.array : split, join;
import std.ascii : isDigit;
import std.base64 : Base64;
import std.bitmanip : bigEndianToNative;
import std.conv : to;
import std.format : format;
import std.math : abs, sqrt;
import std.string : toLower, toUpper;
import std.utf : toUTF8;

alias Send = string delegate(string);

private string reason(string code)
{
    switch (code)
    {
        case "paused": return "A manual edit or a gesture is in progress. Wait for the artist to finish.";
        case "repeat-full": return "Reduce the number of copies to fit the 1,024-object limit.";
        case "repeat-outside": return "Some artwork would leave the page. Reduce the step or move the center.";
        case "appearance-kind": return "Match open paths to open paths or closed shapes to closed shapes.";
        case "needs-gradients": return "Use visible, unlocked shapes with gradient fills. Check each ID with studio_get.";
        case "color-mismatch": return "Every target must match the source paint. Read studio_find_color again and check the IDs.";
        case "needs-paint": return "Choose visible artwork outside masks with the requested stroke or fill enabled. Check studio_get.";
        case "wrong-view": return "Inspect the objects and studio_guides. The paths must fit in the stated source view.";
        case "pose-closed": return "Open the pose guide in Studio with Ctrl+Shift+F9 before moving a joint.";
        case "pose-changed": return "The pose changed. Read studio_pose again before moving a joint.";
        case "pose-constraint": return "Check the joint, reach, bend limits, pins and canvas. Use reach on a wrist or ankle and plant on the pelvis. Read studio_pose for active locks.";
        case "face-off": return "Use studio_pose_face with action add before editing landmarks.";
        case "face-order": return "Keep at least four percentage points between eyeLevel, noseLevel and mouthLevel in that order.";
        case "hand-shape-off": return "Use studio_pose_hand_shape with action add before adjusting the outline.";
        case "thumbs-off": return "Use studio_pose_thumbs with action add before adjusting thumbs.";
        case "finger-bends-off": return "Use studio_pose_finger_bends with action add before adjusting finger joints.";
        case "fingers-off": return "Use studio_pose_fingers with action add before adjusting finger lengths or spread.";
        case "finger-order": return "Keep tips in order, joints beyond the palm and lines separate. Check bends, lengths, spacing and spread.";
        case "bases-off": return "Use studio_pose_bases with action add before spacing the fingers.";
        case "base-order": return "Keep index, middle, ring and little in order at least 10 percentage points apart.";
        case "palms-off": return "Use studio_pose_palms with action add before editing a palm.";
        case "head-off": return "Use studio_pose_head with action add before editing the tilted head guide.";
        case "forms-off": return "Use studio_pose_forms with action add before editing rib cage or pelvis settings.";
        case "contact-blocked": return "Check the floor, planted end, pins, knee limits, reachable distance and page edges. Flatten a roll before switching ends.";
        case "feet-off": return "Use studio_pose_feet with action add before moving a heel, toe or floor.";
        case "pose-size": return "Check the canvas edges, knee limits and coincident endpoints in studio_pose. Try a smaller change.";
        case "pose-range": return "The joint or a connected joint would leave the canvas. Choose a closer position.";
        case "guide-changed": return "The guide changed. Call studio_guides and reassess the edit.";
        case "no-component": return "Choose visible artwork, a grouped member or the appropriate layer or mask row.";
        case "outside-ids": return "A change targets a path outside the allowed IDs.";
        case "outside-region": return "Rendered pixels would change outside the allowed region.";
        case "no-visible-change": return "No visible change at document resolution.";
        case "proposal-busy": return "Review and resolve the pending proposal first.";
        case "stale-proposal": return "The proposal is no longer available. Review the current drawing.";
        case "stale-preview": return "This image is out of date. Call studio_preview again and use its revision and mapping.previewId.";
        case "stale": return "The revision changed. Read the drawing and reassess the edit.";
        case "review-busy": return "Studio cannot open a comparison now. Let the artist finish the current review or gesture and leave room for both panes.";
        case "conflict": return "The file changed on disk. Ask the artist to resolve the conflict.";
        case "locked": return "An object or layer is locked. The artist controls locks in Studio.";
        case "would-crop": return "This size could crop artwork. Try fit, another anchor or a larger size.";
        case "stroke-too-wide": return "An outline would exceed 96 pixels. Try a smaller enlargement or turn off fit.";
        case "zero-size": return "The path bounds need a nonzero size on the requested axes.";
        case "size-limit": return "These dimensions exceed the canvas or scaling limits.";
        case "crowded": return "The selected paths do not fit between the two outer objects. Leave more space first.";
        case "out-of-range": return "A handle or gradient would exceed drawing limits. Try top-left or a smaller change.";
        case "invalid": return "Check the object ID, geometry, paint and object count. Studio rejected the operation.";
        case "empty": return "That pixel is empty. Choose painted artwork or use the white background.";
        case "empty-preview": return "No visible pixels to trim. Try a larger rendering, a different crop or trim set to false.";
        case "render-failed": return "Studio could not render the drawing. Inspect the document and try again.";
        case "history-memory": return "Studio could not reserve Undo memory. The drawing is unchanged. Free memory and retry.";
        case "scratch-memory": return "Studio could not allocate a temporary drawing. Free memory and retry.";
        case "write-failed": return "Studio could not save. Check the drawing and destination before trying again.";
        default: return "Studio rejected the request.";
    }
}

private struct Reply
{
    uint revision;
    string body;
}

private string take(ref string data)
{
    import std.algorithm : countUntil;
    auto end = data.countUntil(' ');
    if (end < 0) end = data.length;
    check(end > 0);
    auto word = data[0..end];
    data = end == data.length ? null : data[end+1..$];
    return word;
}

private uint number(ref string data)
{
    auto word = take(data);
    foreach (c; word) check(c.isDigit);
    return word.to!uint;
}

private J lineWidth(float value)
{
    return cast(int)value == value ? J(cast(int)value) : J(cast(double)value);
}

private J describeInk(ref const Dynamics d)
{
    return obj("levels",d.levels[].dup,"stops",d.stops[].dup,"range",[d.start,d.end],
               "response",d.response,"floor",d.floor,"entry",d.entry,"exit",d.exit,
               "variation",d.variation,"seed",d.seed);
}

private J nullableID(uint id) { return id ? J(id) : J.init; }
private string rgb(uint value) { return format!"#%06X"(value); }
private J pair(Point p) { return J([p.x, p.y]); }

// Use Studio's own document parser for every version returned by Live.
private J describe(ref const Stroke s, bool summary)
{
    auto item = obj("id", s.id, "type", s.closed ? "shape" : "curve", "name", s.label.toUTF8,
                    "layer", s.layer, "layerOpacity", s.layerOpacity, "layerBlend", blendNames[s.layerBlend],
                    "clipBase", s.clipBase, "maskFor", s.maskFor, "layerMask", maskNames[s.layerMask],
                    "visible", !s.invisible, "locked", s.frozen,
                    "objectVisible", !s.hidden, "objectLocked", s.locked, "group",
                    s.groupName.length ? J(s.groupName.toUTF8) : J.init, "coat", nullableID(s.coat));
    if (summary) return item;
    auto p = s.style.paint;
    item["width"] = lineWidth(s.style.width);
    item["taper"] = profiles[s.style.profile];
    if (!s.closed)
    {
        item["taperRange"] = J([s.taperFrom,s.taperTo]);
        item["pressure"] = J(s.pressure.levels[].dup);
        item["dynamics"] = describeInk(s.dynamics);
        item["pressureRange"] = J([s.pressure.start,s.pressure.end]);
    }
    item["stroke"] = obj("color", rgb(p.stroke), "enabled", p.outline, "opacity", p.strokeOpacity);
    item["fill"] = obj("color", rgb(p.fill), "enabled", p.solid, "opacity", p.fillOpacity);
    item["component"] = J.init;
    if (s.component.kind != Attachment.none)
    {
        const c = s.component;
        item["component"] = obj("source",c.source,"kind",attachmentKeys[c.kind],"index",c.index,
            "pieces",c.pieces,"width",c.width,"spacing",c.spacing,"density",c.density,
            "gravity",c.gravity,"dx",c.dx,"dy",c.dy,"rest",c.rest,"local",c.local);
    }
    item["lighting"] = J.init;
    if (s.lighting.material != Finish.none)
    {
        auto setup = obj("material",finishKeys[s.lighting.material],"color",rgb(s.lighting.base));
        static foreach (f; lightFields) setup[f] = __traits(getMember,s.lighting,f);
        item["lighting"] = setup;
    }
    item["gradient"] = J.init;
    auto g = s.gradient;
    if (g.kind != FillKind.solid)
    {
        J[] stops;
        foreach (i; 0 .. g.count)
        {
            auto stop = g.at(i, p.fill);
            stops ~= obj("position", stop.position, "color", rgb(stop.rgb), "opacity", stop.opacity);
        }
        item["gradient"] = obj("mode", g.kind == FillKind.linear ? "linear" : "radial",
                               "endColor", rgb(g.endColor), "start", pair(g.start), "end", pair(g.end),
                               "stops", stops);
    }
    J[] nodes;
    if (s.closed)
        foreach (ref n; s.loop.nodes[0..s.loop.count])
            nodes ~= obj("anchor", pair(n.anchor), "incoming", pair(n.incoming), "outgoing", pair(n.outgoing));
    else
        nodes = [obj("anchor", pair(s.a), "outgoing", pair(s.h1)),
                 obj("incoming", pair(s.h2), "anchor", pair(s.b))];
    item["nodes"] = nodes;
    return item;
}

private J layerList(Reply r)
{
    auto input = Reader(r.body ~ "\n");
    LayerStack stack;
    check(readLayers(input,stack));
    input.skip();
    check(input.pos == input.text.length);
    J[] rows;
    foreach (i, ref row; stack.rows[0..stack.count])
    {
        const owner = &stack.rows[stack.artwork(cast(int)i)];
        rows ~= obj("id",row.id,"name",row.label.toUTF8,"visible",!row.hidden,"locked",row.locked,
                    "opacity",row.opacity,"blend",blendNames[row.blend],"clipBase",stack.clipBase(cast(int)i),
                    "mask",maskNames[row.mask],"maskFor",stack.maskFor(cast(int)i),
                    "folder",owner.folderLabel.toUTF8,"collapsed",owner.collapsed,
                    "folderHidden",owner.folderHidden,"effectiveVisible",!stack.hiddenAt(cast(int)i));
    }
    return obj("revision",r.revision,"layers",rows,"nextId",stack.freeId);
}

private uint[] readIDs(ref string body)
{
    auto count = number(body);
    check(count <= maxCurves);
    uint[] ids;
    foreach (i; 0 .. count)
    {
        auto id = number(body);
        check(id && id < uint.max && !ids.canFind(id));
        ids ~= id;
    }
    check(!body.length);
    return ids;
}

private J selection(Reply r)
{
    check(take(r.body) == "selection");
    auto primary = number(r.body);
    auto ids = readIDs(r.body);
    check(ids.length ? ids.canFind(primary) : primary == 0);
    return obj("revision", r.revision, "primary", nullableID(primary), "ids", ids);
}

private J readPose(Reply r)
{
    check(take(r.body) == "pose");
    const versionId = number(r.body);
    auto mode = take(r.body);
    check(versionId && ["hidden","tracing","editing"].canFind(mode) && take(r.body) == "canvas");
    Page page;
    page.width = number(r.body);
    page.height = number(r.body);
    check(page.valid() && take(r.body) == "undo");
    auto undo = number(r.body);
    check(take(r.body) == "redo");
    auto redo = number(r.body);
    check(undo <= PoseEditor.limit && redo <= PoseEditor.limit-undo && take(r.body) == "joints");
    const n = number(r.body);
    check(n == jointCount || (!n && mode == "hidden" && !undo && !redo));
    auto reader = Reader(r.body);
    auto joints = obj();
    Pose guide;
    guide.present = n != 0;
    foreach (i; 0 .. n)
    {
        check(reader.take(jointKeys[i]));
        const p = reader.point();
        check(!reader.failed && p.x >= 0 && p.y >= 0 && p.x <= page.width && p.y <= page.height);
        joints[jointKeys[i]] = pair(p);
        guide.joints[i] = JointPoint.fromPage(page,p);
    }
    reader.skip();
    uint pivot, pins;
    if (reader.pos < reader.text.length)
    {
        check(reader.take("locks"));
        pivot = reader.number(1);
        pins = reader.number(3);
        reader.skip();
    }
    const configured = reader.pos < reader.text.length;
    if (configured) check(n == jointCount && reader.take("bends"));
    auto bends = obj();
    if (n) foreach (limb; 0 .. limbCount)
    {
        string side = "auto";
        uint cap;
        if (configured)
        {
            side = reader.token().idup;
            cap = reader.number(165);
            check(!reader.failed && cap%15 == 0 && ["auto","left","right"].canFind(side));
        }
        const sign = bendSide(guide,limb);
        const angle = bendDegrees(guide,limb,page);
        bends[jointKeys[hinge(limb)]] = obj("side",side,"maxDegrees",cap,
            "actualSide",sign > 0 ? "left" : sign < 0 ? "right" : "inline",
            "degrees",angle < 0 ? J(null) : J(angle));
    }
    reader.skip();
    J feet = J(null);
    auto probe = reader;
    if (reader.pos < reader.text.length && probe.take("feet"))
    {
        check(n == jointCount && reader.take("feet") && reader.take("floor"));
        const y = reader.decimal();
        check(!reader.failed && y >= 0 && y <= page.height);
        guide.ground.present = true;
        guide.ground.floor = JointPoint.fromPage(page,Point(0,y)).y;
        auto marks = obj();
        foreach (i, ref mark; guide.ground.marks)
        {
            const key = footKeys[FootAction.leftHeel+i];
            check(reader.take(key));
            const p = reader.point();
            check(!reader.failed && p.x >= 0 && p.x <= page.width && p.y >= 0 && p.y <= page.height);
            mark = JointPoint.fromPage(page,p);
            marks[key] = pair(p);
        }
        reader.skip();
        probe = reader;
        if (reader.pos < reader.text.length && probe.take("shoes"))
            check(guide.ground.shoes.readFrom(reader) && guide.ground.valid());
        const span = guide.ground.support;
        feet = obj("floorY",y,"points",marks,"left",contactKeys[span.feet[0]],"right",contactKeys[span.feet[1]],
            "support",span.present ? J([JointPoint(span.first,0).pixels(page).x,JointPoint(span.last,0).pixels(page).x]) : J(null),
            "pelvisInside",span.contains(guide.joints[Joint.pelvis].x));
        auto profiles = obj();
        foreach (int side; 0 .. 2)
        {
            const row = guide.ground.shoes.settings[side];
            const shoe = guide.projectShoe(side,page);
            const level = JointPoint(0,guide.ground.level(side)).pixels(page).y;
            J[] edge;
            if (shoe.present) foreach (p; shoe.edge) edge ~= pair(p);
            profiles[palmKeys[side]] = obj("height",row[0],"toe",row[1],"sole",row[2],"depth",row[3],
                "levelY",level,"roll",guide.ground.roll(side,page),"length",shoe.span,
                "profile",shoe.present ? obj("edge",edge,"ankleClearance",shoe.clearance,"checkAnkle",shoe.inverted) : J(null));
        }
        feet["profiles"] = profiles;
        reader.skip();
    }
    J forms = J(null);
    probe = reader;
    if (reader.pos < reader.text.length && probe.take("forms"))
    {
        check(n == jointCount && reader.take("forms") && guide.forms.readFrom(reader));
        reader.skip();
        probe = reader;
        if (reader.pos < reader.text.length && probe.take("view")) check(guide.forms.view.readFrom(reader));
        const v = guide.forms.view;
        const camera = guide.formCamera(page);
        forms = obj("view",obj("pitch",v.pitch,"perspective",v.perspective,"focus",pair(camera.focus),
                    "focalPixels",camera.inverse ? J(1/camera.inverse) : J(null),
                    "horizonY",camera.inverse ? J(camera.horizon(v.pitch)) : J(null)));
        foreach (i, key; formKeys)
        {
            auto record = obj();
            foreach (j, field; fieldKeys) record[field] = guide.forms.settings[i][j];
            const f = guide.projectForm(cast(int)i,page);
            record["projection"] = f.present ?
                obj("center",pair(f.center),"size",J([f.width,f.height,f.depth]),
                    "lateral",pair(f.lateral),"vertical",pair(f.vertical),"forward",pair(f.forward),
                    "depthWeights",J([f.kx,f.ky,f.kz]),"front",pair(f.sample(1,0,1)),
                    "rimCenter",pair(f.rimCenter),"rimX",pair(f.rimX),"rimY",pair(f.rimY)) : J(null);
            forms[key] = record;
        }
        reader.skip();
    }
    J palms = J(null);
    probe = reader;
    if (reader.pos < reader.text.length && probe.take("palms"))
    {
        check(n == jointCount && guide.palms.readFrom(reader));
        reader.skip();
        probe = reader;
        if (reader.pos < reader.text.length && probe.take("bases")) check(guide.palms.bases.readFrom(reader));
        reader.skip();
        probe = reader;
        if (reader.pos < reader.text.length && probe.take("fingers"))
            check(guide.palms.bases.fingers.readFrom(reader) && guide.palms.valid());
        reader.skip();
        probe = reader;
        if (reader.pos < reader.text.length && probe.take("finger-bends"))
            check(guide.palms.bases.fingers.bends.readFrom(reader) && guide.palms.valid());
        reader.skip();
        probe = reader;
        if (reader.pos < reader.text.length && probe.take("thumbs"))
            check(guide.palms.bases.fingers.thumbs.readFrom(reader) && guide.palms.valid());
        reader.skip();
        probe = reader;
        if (reader.pos < reader.text.length && probe.take("hand-shape"))
            check(guide.palms.bases.fingers.thumbs.shape.readFrom(reader) && guide.palms.valid());
        reader.skip();
        probe = reader;
        if (reader.pos < reader.text.length && probe.take("grip"))
            check(guide.palms.bases.fingers.thumbs.shape.grip.readFrom(reader) && guide.palms.valid());
        palms = obj();
        foreach (side, key; palmKeys)
        {
            auto record = obj();
            foreach (i,field; palmFields) record[field] = guide.palms.settings[side][i];
            const p = guide.projectPalm(cast(int)side,page);
            J settings = J(null), points = J(null);
            if (guide.palms.bases.present)
            {
                settings = obj();
                foreach (i,field; baseFields) settings[field] = guide.palms.bases.settings[side][i];
            }
            if (p.hasBases)
            {
                points = obj();
                foreach (i,point; p.bases) points[baseFields[i]] = pair(point);
            }
            J fingers = J(null), tips = J(null);
            if (guide.palms.bases.fingers.present)
            {
                fingers = obj();
                foreach (i,field; fingerFields) fingers[field] = guide.palms.bases.fingers.settings[side][i];
            }
            if (p.hasFingers)
            {
                tips = obj();
                foreach (i,tip; p.tips) tips[baseFields[i]] = pair(tip);
            }
            J angles = J(null), fingerJoints = J(null);
            if (guide.palms.bases.fingers.bends.present)
            {
                angles = obj();
                foreach (i,field; fingerBendFields) angles[field] = guide.palms.bases.fingers.bends.settings[side][i];
            }
            if (p.hasBends)
            {
                fingerJoints = obj();
                foreach (i,where; p.nearJoint)
                    fingerJoints[baseFields[i]] = obj("near",pair(where),"far",pair(p.farJoint[i]));
            }
            J thumb = J(null);
            if (guide.palms.bases.fingers.thumbs.present)
            {
                thumb = obj();
                foreach (i,field; thumbFields) thumb[field] = guide.palms.bases.fingers.thumbs.settings[side][i];
            }
            record["thumb"] = thumb;
            J shape = J(null), outline = J(null);
            if (guide.palms.bases.fingers.thumbs.shape.present)
            {
                shape = obj();
                foreach (i,field; shapeFields) shape[field] = guide.palms.bases.fingers.thumbs.shape.settings[side][i];
            }
            record["handShape"] = shape;
            const grip = guide.palms.bases.fingers.thumbs.shape.grip.settings[side];
            record["grip"] = guide.palms.bases.fingers.thumbs.shape.present ?
                obj("order",grip[0],"tilt",grip[1],"gap",grip[2],"slide",grip[3]) : J(null);
            J card = J(null);
            if (p.card.order)
            {
                J[] corners;
                foreach (corner; p.card.corners) corners ~= pair(corner);
                card = obj("indexTarget",pair(p.card.index),"thumbTarget",pair(p.card.thumb),
                    "behind",p.card.order == 1 ? "thumb" : "index","corners",corners);
            }
            if (p.hasShape)
            {
                J[] knots;
                foreach (ref knot; p.outline.knots)
                    knots ~= obj("at",pair(knot.at),"incoming",pair(knot.incoming),"outgoing",pair(knot.outgoing));
                outline = obj("tightBases",p.outline.tight,"knots",knots);
            }
            const t = p.thumb;
            auto projectedThumb = t.present ? obj("root",pair(t.root),"joint",pair(t.joint),"tip",pair(t.tip),
                "gap",t.gap,"contact",t.contact) : J(null);
            record["fingerBends"] = angles;
            record["fingers"] = fingers;
            record["bases"] = settings;
            record["projection"] = p.present ? obj("wrist",pair(p.wrist),"knuckles",pair(p.knuckles),
                "wristA",pair(p.wristA),"wristB",pair(p.wristB),"edgeA",pair(p.edgeA),"edgeB",pair(p.edgeB),
                "bases",points,"tips",tips,"fingerJoints",fingerJoints,"card",card,"thumb",projectedThumb,"outline",outline) : J(null);
            palms[key] = record;
        }
        reader.skip();
    }
    J head = J(null);
    if (reader.pos < reader.text.length)
    {
        check(n == jointCount && guide.headGuide.readFrom(reader));
        reader.skip();
        if (reader.pos < reader.text.length)
        {
            probe = reader;
            check(probe.take("head-pitch") ? guide.headGuide.readPitch(reader) : guide.headGuide.readFeatures(reader));
        }
        const h = guide.projectHead(page);
        auto visible = obj();
        J landmark(string name, HeadSample mark)
        {
            visible[name] = mark.visible;
            return pair(mark.point);
        }
        head = obj("center",pair(h.center),"crown",landmark("crown",h.sample(0,-1)),
                   "chin",landmark("chin",h.sample(0,1)),
                   "eyeLineCenter",landmark("eyeLineCenter",h.sample(0,h.eyeY)),
                   "leftEye",landmark("leftEye",h.eyeMark(false)),
                   "rightEye",landmark("rightEye",h.eyeMark(true)));
        foreach (i,key; headKeys) head[key] = guide.headGuide.settings[i];
        J marks = J(null);
        if (h.features.present)
        {
            marks = obj("nose",landmark("nose",h.noseMark),"mouthCenter",landmark("mouthCenter",h.mouthMark),
                        "mouthLeft",landmark("mouthLeft",h.mouthMark(-1)),
                        "mouthRight",landmark("mouthRight",h.mouthMark(1)));
            foreach (i,key; featureKeys) marks[key] = h.features.settings[i];
            foreach (right; [false,true])
            {
                const name = right ? "rightEar" : "leftEar";
                marks[name] = obj("top",landmark(name ~ "Top",h.earMark(right,-1)),
                                  "center",landmark(name,h.earMark(right)),
                                  "base",landmark(name ~ "Base",h.earMark(right,1)),
                                  "far",h.farEar(right));
            }
        }
        head["visible"] = visible;
        head["features"] = marks;
        reader.skip();
    }
    check(!reader.failed && reader.pos == reader.text.length);
    // Derive distances from the returned guide so even an older editor
    // can provide measurements without changing the pose reply format.
    auto sizes = obj();
    if (n) foreach (i, name; measureKeys) sizes[name] = guide.measure(cast(int)i,page);
    return obj("revision",r.revision,"poseRevision",versionId,"mode",mode,"bends",bends,"feet",feet,
               "proportions",n ? sizes : J(null),"forms",forms,"headGuide",head,"palms",palms,
               "pivot",pivot != 0,"pins",["off","left","right","both"][pins],
               "canvas",obj("width",page.width,"height",page.height),"undo",undo,"redo",redo,"joints",joints);
}

private J brushes(Reply r)
{
    check(take(r.body) == "brushes");
    J[] list;
    foreach (slot; 1 .. 7)
    {
        auto reader = Reader(take(r.body));
        auto width = reader.lineWidth();
        check(!reader.failed);
        auto taper = take(r.body);
        auto color = take(r.body);
        auto opacity = number(r.body);
        auto steady = take(r.body);
        check(width && width <= 96 && profiles[].canFind(taper) && isRGB(color) && opacity <= 100 &&
              ["off","low","high","adaptive"].canFind(steady));
        uint[] levels;
        foreach (i; 0 .. 9)
        {
            auto p = number(r.body);
            check(p && p <= 100);
            levels ~= p;
        }
        list ~= obj("slot",slot,"width",lineWidth(width),"taper",taper,"color",color,"opacity",opacity,
                    "stabilizer",steady,"pressure",levels);
    }
    const extended = r.body.length != 0;
    auto input = Reader(r.body);
    if (extended) check(input.take("extended"));
    foreach (ref b; list)
    {
        Dynamics ink;
        b["name"] = J.init;
        if (extended)
        {
            auto tag = input.token();
            if (tag == "name")
            {
                ObjectName title = 0;
                check(input.name(title));
                size_t n;
                while (n < title.length && title[n]) ++n;
                b["name"] = title[0..n].toUTF8;
            }
            else check(tag == "none");
            check(input.envelope(ink));
        }
        b["dynamics"] = describeInk(ink);
    }
    input.skip();
    check(!input.failed && input.pos == r.body.length);
    return obj("revision",r.revision,"brushes",list);
}

private J guides(Reply r, bool includeFace, bool eyeCenters)
{
    uint fieldNumber(string name)
    {
        check(take(r.body) == name);
        return number(r.body);
    }
    bool flag(string name)
    {
        const value = fieldNumber(name);
        check(value <= 1);
        return value == 1;
    }
    double position(double expected)
    {
        const value = take(r.body).to!double;
        check(abs(value-expected) < 1e-8);
        return expected;
    }
    check(take(r.body) == "guides");
    Page page;
    page.width = fieldNumber("canvas");
    page.height = number(r.body);
    check(page.valid());
    const visible = flag("visible");
    FigureGuides g;
    g.columns = fieldNumber("columns");
    g.halves = fieldNumber("halves");
    g.margin = fieldNumber("margin");
    g.subdivisions = flag("divisions");
    const show = flag("landmarks");
    check(g.valid() && (visible || !show));
    check(take(r.body) == "axes");
    static immutable names = ["front","side","back","three-quarter"];
    J[] views;
    foreach (i; 0 .. g.columns)
    {
        const b = g.columnBounds(page,i);
        const crop = b.valid(page) ? obj("x",b.x,"y",b.y,"width",b.width,"height",b.height) : J.init;
        views ~= obj("view",names[i],"centerX",position(g.axis(page,i)),"crop",crop);
    }
    check(take(r.body) == "levels");
    J[] levels;
    foreach (i; 0 .. g.halves+1)
        levels ~= obj("heads",i/2.0,"y",position(g.level(page,i)));
    Landmarks marks;
    auto lines = obj();
    foreach (i,key; ["shoulders","waist","hips","knees"])
    {
        marks.percent[i] = fieldNumber(key);
        check(marks.percent[i] >= 1 && marks.percent[i] <= 99);
        lines[key] = obj("percent",marks.percent[i],"y",position(marks.level(page,g,cast(int)i)));
    }
    check(marks.valid());
    auto result = obj("revision",r.revision,"canvas",obj("width",page.width,"height",page.height),
               "visible",visible,"columns",views,"heightInHeads",g.halves/2.0,
               "marginPercent",g.margin,"halfDivisions",g.subdivisions,"levels",levels,
               "landmarksVisible",show,"landmarks",lines);
    if (includeFace)
    {
        const showFace = flag("face");
        check(visible || !showFace);
        FaceGuides face;
        auto features = obj();
        foreach (i,key; ["eyes","nose","mouth"])
        {
            face.percent[i] = fieldNumber(key);
            check(face.percent[i] >= 1 && face.percent[i] <= 99);
            features[key] = obj("percent",face.percent[i],"y",position(face.level(page,g,cast(int)i)));
        }
        check(face.valid());
        result["faceVisible"] = showFace;
        result["face"] = features;
        if (eyeCenters)
        {
            face.spacing = fieldNumber("spacing");
            check(face.valid() && take(r.body) == "left-eye");
            const left = position(face.eyeX(page,g,false));
            check(take(r.body) == "right-eye");
            const right = position(face.eyeX(page,g,true));
            result["eyeCenters"] = obj("spacingPercent",face.spacing,"leftX",left,"rightX",right);
        }
    }
    check(!r.body.length);
    return result;
}

private J palette(Reply r, string name)
{
    check(take(r.body) == "colors");
    J[] colors, gradients;
    foreach (slot; 1 .. 17)
    {
        auto color = take(r.body);
        check(isRGB(color));
        colors ~= obj("slot", slot, "color", color);
    }
    foreach (slot; 1 .. 7)
    {
        auto mode = take(r.body);
        auto count = number(r.body);
        check((mode == "linear" || mode == "radial") && count >= 2 && count <= 8);
        J[] stops;
        foreach (i; 0 .. count)
        {
            auto position = number(r.body);
            auto color = take(r.body);
            auto opacity = number(r.body);
            check(position <= 100 && opacity <= 100 && isRGB(color));
            stops ~= obj("position", position, "color", color, "opacity", opacity);
        }
        stopFields(stops);
        gradients ~= obj("slot", slot, "mode", mode, "stops", stops);
    }
    check(!r.body.length);
    return obj("revision", r.revision, "palette", name, "colors", colors, "gradients", gradients);
}

// All argument fields have passed the advertised schema before formatting.
private uint asUint(J v) { return cast(uint)v.get!double; }
private string token(J v)
{
    switch (v.type)
    {
        case Kind.string: return v.str;
        case Kind.true_: return "on";
        case Kind.false_: return "off";
        case Kind.array:
            string[] parts;
            foreach (part; v.array) parts ~= token(part);
            return parts.join(" ");
        case Kind.float_:
            auto n = v.get!double;
            return cast(long)n == n ? (cast(long)n).to!string : format!"%.17g"(n);
        case Kind.integer:
        case Kind.uinteger: return v.toString;
        default: throw new Exception("Invalid Studio field.");
    }
}

private string quoted(string name) { return "\"" ~ name ~ "\""; }
private string coord(J point)
{
    auto x = point[0].get!double, y = point[1].get!double;
    check(x >= 0 && x <= maxPageEdge && y >= 0 && y <= maxPageEdge, "An anchor must be on the page.");
    return token(point);
}

private string stopFields(J[] stops, string first = null, string last = null)
{
    auto fields = stops.length.to!string;
    int previous = -1;
    foreach (i, stop; stops)
    {
        int position = cast(int)asUint(stop["position"]);
        check(position > previous && (i || !position) && (i+1 < stops.length || position == 100),
              "Use ordered stops with distinct positions including 0 and 100.");
        previous = position;
        fields ~= " " ~ position.to!string ~ " " ~ stop["color"].str ~ " " ~ token(stop["opacity"]);
    }
    check((!first.length || first.toUpper == stops[0]["color"].str.toUpper) &&
          (!last.length || last.toUpper == stops[$-1]["color"].str.toUpper),
          "Endpoint colors must agree with the stop list.");
    return fields;
}

private string axis(J g, string first, bool includeFirst)
{
    check(g.has("start") && g.has("end") && (g.has("endColor") || g.has("stops")),
          "Supply the gradient axis and endColor or a full stop list.");
    auto a = g["start"], b = g["end"];
    auto dx = a[0].get!double-b[0].get!double, dy = a[1].get!double-b[1].get!double;
    check(sqrt(dx*dx+dy*dy) >= 0.01, "Separate the gradient stops by at least 0.01 document pixels.");
    string last = g.field("endColor", J("")).str;
    string suffix;
    if (g.has("stops"))
    {
        auto list = g["stops"].array;
        suffix = " stops " ~ stopFields(list, first, last);
        if (!first.length) first = list[0]["color"].str;
        if (!last.length) last = list[$-1]["color"].str;
    }
    return g["mode"].str ~ " " ~ last ~ " " ~ token(a) ~ " " ~ token(b) ~
           (includeFirst && first.length ? " " ~ first : "") ~ suffix;
}

private string primitive(J a)
{
    const kind = a["kind"].str;
    check(a.has("sides") == (kind == "polygon"),"Polygons require sides. Omit sides for all other shapes.");
    check(a.has("tips") == (kind == "star") && (!a.has("depth") || kind == "star"),
          "A star requires tips. Only a star uses tips or depth.");
    check(!a.has("radius") || kind == "rounded","Use radius only for a rounded box.");
    auto start = a["start"], end = a["end"];
    check(start[0].get!double != end[0].get!double && start[1].get!double != end[1].get!double,
          "The bounding box needs nonzero width and height.");
    auto spec = "preset " ~ coord(start) ~ " " ~ coord(end) ~ " " ~ kind;
    if (kind == "rounded") return spec ~ " " ~ token(a.field("radius",J(20)));
    if (kind == "polygon") return spec ~ " " ~ token(a["sides"]);
    if (kind == "star") return spec ~ " " ~ token(a["tips"]) ~ " " ~ token(a.field("depth",J(55)));
    return spec;
}

private string record(J a, bool shape)
{
    string geometry;
    auto fill = a.field("fill", J("")).str;
    string shading;
    if (shape)
    {
        if (a.has("kind")) geometry = primitive(a);
        else
        {
            auto nodes = a["nodes"].array;
            geometry = "nodes " ~ nodes.length.to!string;
            foreach (n; nodes)
            {
                auto anchor = n["anchor"];
                geometry ~= " node " ~ coord(anchor) ~ " " ~ token(n.field("incoming", anchor)) ~
                            " " ~ token(n.field("outgoing", anchor));
            }
        }
        if (a.has("gradient"))
        {
            auto g = a["gradient"];
            shading = " gradient " ~ axis(g, fill, false);
            if (!fill.length && g.has("stops")) fill = g["stops"][0]["color"].str;
            check(fill.length != 0, "Supply a fill for the gradient start.");
        }
        check(fill.length || a.has("stroke"), "Choose a stroke, a fill or both.");
    }
    else
        geometry = "cubic " ~ coord(a["start"]) ~ " " ~ token(a["outgoing"]) ~ " " ~
                   token(a["incoming"]) ~ " " ~ coord(a["end"]);
    auto lineAlpha = token(a.field("strokeOpacity", J(100)));
    auto fillAlpha = token(a.field("fillOpacity", J(100)));
    string state;
    if (shading.length || lineAlpha != "100" || fillAlpha != "100")
        state = " state visible editable group - opacity " ~ lineAlpha ~ " " ~ fillAlpha;
    return quoted(a["name"].str) ~ state ~
        " width " ~ token(a.field("width", J(4))) ~ " taper " ~ a.field("taper", J("even")).str ~
        " stroke " ~ (a.has("stroke") ? a["stroke"].str ~ " on" : "#1B1B25 off") ~
        " fill " ~ (fill.length ? fill ~ " on" : "#FFFFFF off") ~ shading ~ " " ~ geometry;
}

private string pixelFields(J a)
{
    return token(a["x"]) ~ " " ~ token(a["y"]) ~ " " ~ a.field("background", J("transparent")).str;
}

private bool centeredSymmetry(J a)
{
    return a.has("symmetry") && (a["symmetry"].str == "radial" || a["symmetry"].str == "kaleidoscope");
}

private uint sectorCount(J a)
{
    const mirrored = a["symmetry"].str == "kaleidoscope";
    const count = asUint(a.field("sectors",J(mirrored ? 8 : 6)));
    check(!mirrored || (count >= 4 && count <= 16 && count % 2 == 0),
        "Choose an even sector count from 4 to 16 for kaleidoscope symmetry.");
    return count;
}

private string editCommand(string tool, J a)
{
    string val(string key) { return token(a[key]); }
    string values(string fields)
    {
        string result;
        foreach (key; fields.split) result ~= " " ~ val(key);
        return result;
    }
    auto id = a.has("id") ? val("id") : null;
    switch (tool)
    {
        case "resize_canvas":
            return "resize" ~ values("width height anchor") ~ (a.field("fit",J(false)).boolean ? " fit" : "");
        case "canvas":
            check(Page(cast(int)asUint(a["width"]),cast(int)asUint(a["height"])).valid(),
                  "Choose a width and height of 1 to 8192 pixels each.");
            return "canvas" ~ values("width height");
        case "set_variants":
            return "variants " ~ a["layers"].array.length.to!string ~ " " ~ val("layers");
        case "layer":
            const op = val("action");
            check((op == "add" || op == "rename" || op == "folder" || op == "rename-folder") == a.has("name"),
                  "Supply a name for add, rename, folder or rename-folder only.");
            const placement = op == "above" || op == "below" || op == "folder-above" || op == "folder-below";
            check(placement == a.has("target"),"Supply a target artwork ID only for direct layer or folder ordering.");
            check((op == "assign") == a.has("ids"),"Supply object IDs only for assign.");
            check((op == "blend") == a.has("mode"),"Supply mode only for blend.");
            check((op == "opacity") == a.has("percent"),"Supply percent only for opacity.");
            if (placement) return "layer " ~ val("layer") ~ " " ~ op ~ " " ~ val("target");
            return "layer " ~ val("layer") ~ " " ~ op ~ (a.has("name") ? " " ~ quoted(val("name")) :
                a.has("mode") ? " " ~ val("mode") :
                a.has("percent") ? " " ~ val("percent") :
                a.has("ids") ? " " ~ a["ids"].array.length.to!string ~ " " ~ val("ids") : "");
        case "move": return tool ~ values("id dx dy");
        case "apply_brush": return "apply-brush" ~ values("id slot");
        case "brush_stroke":
        case "pencil":
            string line = tool == "brush_stroke" ? "brush-stroke " ~ val("slot") :
                "pencil " ~ token(a.field("width",J(16))) ~ " " ~ a.field("taper",J("both")).str ~
                " " ~ val("color") ~ " " ~ token(a.field("opacity",J(100)));
            line ~= " " ~ a.field("mode",J("smooth")).str ~ " " ~ a["points"].array.length.to!string;
            foreach (p; a["points"].array) line ~= " " ~ coord(p);
            if (a.has("stabilizer")) line ~= " steady " ~ val("stabilizer");
            if (a.has("pressure"))
            {
                check(a["pressure"].array.length == a["points"].array.length,
                    "Supply exactly one pressure percentage per point.");
                line ~= " pressure " ~ val("pressure");
            }
            if (centeredSymmetry(a))
            {
                check(!a.has("position"), "Use center for radial or kaleidoscope symmetry.");
                line ~= " symmetry " ~ val("symmetry") ~ " " ~ sectorCount(a).to!string;
                if (a.has("center")) line ~= " " ~ coord(a["center"]);
                return line;
            }
            check(!a.has("center") && !a.has("sectors"), "Choose radial or kaleidoscope symmetry to set center or sectors.");
            check(!a.has("position") || a.has("symmetry"), "Choose a symmetry axis before setting its position.");
            if (a.has("symmetry"))
            {
                line ~= " symmetry " ~ val("symmetry") ~ (a.has("position") ? values("position") : "");
            }
            return line;
        case "dynamics":
        {
            auto line = tool ~ values("id");
            if (a.has("reset"))
            {
                check(a["reset"].boolean && a.object.length == 3,"Use reset alone with revision and id.");
                return line ~ " reset";
            }
            check(a.object.length > 2,"Choose at least one width control.");
            foreach (k; ["levels","stops","response","floor","entry","exit","variation","seed"])
                if (a.has(k)) line ~= " " ~ k ~ " " ~ val(k);
            return line;
        }
        case "pressure": return tool ~ values("id levels");
        case "width": return tool ~ values("id width");
        case "order": return tool ~ values("id index");
        case "taper": return tool ~ values("id taper");
        case "visible": return tool ~ values("id visible");
        case "opacity": return tool ~ values("id channel percent");
        case "paint": return val("channel") ~ values("id color enabled");
        case "remove": return tool ~ " " ~ id;
        case "rename": return "rename " ~ id ~ " " ~ quoted(val("name"));
        case "pick":
            check((val("target") == "stop") == a.has("slot"), "Supply a slot only when picking a gradient stop.");
            return "pick" ~ values("id target") ~ (a.has("slot") ? values("slot") : "") ~ " " ~ pixelFields(a);
        case "preset":
            check(val("target") != "gradient" || asUint(a["slot"]) <= 6, "Use gradient slots 1 to 6.");
            return tool ~ values("id palette target slot");
        case "stops": return "stops " ~ id ~ " " ~ stopFields(a["stops"].array);
        case "gradient":
            if (val("mode") == "solid")
            {
                check(a.object.length == 3, "Solid uses the existing fill color.");
                return "gradient " ~ id ~ " solid";
            }
            return "gradient " ~ id ~ " " ~ axis(a, a.field("startColor", J("")).str, true);
        case "bend":
            check(a["t"].get!double > 0 && a["t"].get!double < 1,"Choose t strictly between zero and one.");
            return "bend" ~ values("id edge t dx dy");
        case "point":
            if (val("kind") == "anchor")
            {
                check(!a.has("coupling"), "Coupling applies only to shape handles.");
                coord(a["position"]);
            }
            return val("kind") ~ values("id node position") ~ (a.has("coupling") ? values("coupling") : "");
        case "node":
            bool split = val("operation") == "split";
            check(split ? a.has("t") && a["t"].get!double > 0 && a["t"].get!double < 1 : !a.has("t"),
                  "Only split needs t, with 0 < t < 1.");
            return "node" ~ values("id node operation") ~ (split ? values("t") : "");
        case "group":
        case "erase":
        case "coat":
        case "parts":
        case "lighting":
        case "replace_color":
        case "adjust_tone":
        case "shift_hue":
        case "adjust_saturation":
        case "gradient_axis":
        case "match_appearance":
        case "match_stops":
        case "reverse_gradients":
        case "copy_view":
        case "position":
        case "repeat_grid": case "repeat_ring":
        case "mirror_copy":
        case "align_guide":
        case "resize_objects":
        case "match_size":
        case "align_objects":
        case "distribute":
        case "transform_set":
        case "transform":
            string target = "transform " ~ id;
            if (a.has("ids"))
            {
                bool[uint] used;
                foreach (item; a["ids"].array)
                {
                    uint n = asUint(item);
                    check((n in used) is null, "List each object ID only once.");
                    used[n] = true;
                }
                auto ids = used.length.to!string ~ " " ~ val("ids");
                if (tool == "erase")
                {
                    auto path = "erase " ~ val("diameter") ~ " " ~ ids ~ " " ~ a["points"].array.length.to!string;
                    foreach (p; a["points"].array) path ~= " " ~ coord(p);
                    return path;
                }
                if (tool == "resize_objects")
                {
                    check(a.has("width") || a.has("height"),"Give a width, a height or both dimensions.");
                    auto resize = "resize-objects " ~ ids;
                    if (!a.has("height")) return resize ~ " width" ~ values("width");
                    if (!a.has("width")) return resize ~ " height" ~ values("height");
                    return resize ~ " both" ~ values("width height");
                }
                if (tool == "distribute")
                    return "distribute " ~ ids ~ values("axis") ~ (a.field("mode",J("centers")).str == "gaps" ? " gaps" : "");
                if (tool == "align_objects" || tool == "match_size")
                {
                    check((asUint(a["reference"]) in used) !is null,"Include the fixed reference in ids.");
                    if (tool == "match_size") return "match-size " ~ ids ~ values("reference dimensions");
                    return "align-objects " ~ ids ~ values("reference alignment");
                }
                if (tool == "align_guide") return "align-guide " ~ ids ~ values("guide position");
                if (tool == "coat") return "coat " ~ ids ~ values("mode");
                if (tool == "group")
                    return "group " ~ ids ~ " " ~ (val("group").length ? quoted(val("group")) : "-");
                if (tool == "parts")
                {
                    const action = val("action");
                    auto spec = "parts " ~ ids ~ " " ~ action;
                    if (action != "create")
                    {
                        check(a.object.length == 3,"Only revision, ids and action apply to existing parts.");
                        return spec;
                    }
                    check(used.length == 1 && a.has("kind"),"Choose a kind and a single source.");
                    spec ~= " " ~ val("kind");
                    foreach (i,k; ["width","spacing","density","gravity","dx","dy"])
                        spec ~= " " ~ a.field(k,J([64,18,5,85,80,0][i])).integer.to!string;
                    return spec;
                }
                if (tool == "lighting")
                {
                    const action = val("action");
                    auto spec = "lighting " ~ ids ~ " " ~ action;
                    if (action == "bake" || action == "flat")
                    {
                        check(a.object.length == 3,"Only revision, ids and action apply here.");
                        return spec;
                    }
                    if (action == "linked") check(a.has("color") && a.has("link") && a.object.length == 5,
                        "Supply only revision, ids, action, link and color for a linked change.");
                    spec ~= " " ~ a.field("material",J("cel")).str;
                    static foreach (f; lightFields)
                        spec ~= " " ~ a.field(f,J(__traits(getMember,Lighting.init,f))).integer.to!string;
                    if (a.has("color")) spec ~= " " ~ val("color");
                    return spec;
                }
                if (tool == "replace_color") return "replace-color " ~ ids ~ values("channel source target");
                if (tool == "adjust_tone") return "adjust-tone " ~ ids ~ values("mode percent channel");
                if (tool == "adjust_saturation") return "adjust-saturation " ~ ids ~ values("mode percent channel");
                if (tool == "shift_hue") return "shift-hue " ~ ids ~ values("direction degrees channel");
                if (tool == "gradient_axis") return "gradient-axis " ~ ids ~ values("start end");
                if (tool == "match_stops" || tool == "match_appearance")
                {
                    check((asUint(a["source"]) in used) is null,"Keep the source out of the destination list.");
                    const action = tool == "match_stops" ? "match-stops " : "match-appearance ";
                    return action ~ val("source") ~ " " ~ ids;
                }
                if (tool == "reverse_gradients") return "reverse-gradients " ~ ids;
                if (tool == "copy_view")
                {
                    check(val("from") != val("to"),"Choose two different views.");
                    return "copy-view " ~ ids ~ values("columns from to");
                }
                if (tool == "position") return "position-set " ~ ids ~ values("reference point");
                if (tool == "repeat_grid")
                {
                    const cols = asUint(a["columns"]), rows = asUint(a["rows"]);
                    check(cols*rows > 1 && cols*rows <= maxCurves/used.length,
                          "Choose at least two positions within the object limit.");
                    check((cols == 1 || a["step"][0].get!double != 0) &&
                          (rows == 1 || a["step"][1].get!double != 0),
                          "Each repeated direction requires a nonzero step.");
                    return "repeat-grid " ~ ids ~ values("columns rows step");
                }
                if (tool == "repeat_ring")
                {
                    check(asUint(a["count"]) <= maxCurves/used.length,"Too many copies.");
                    return "repeat-ring " ~ ids ~ values("count") ~ " " ~ coord(a["center"]);
                }
                if (tool == "mirror_copy")
                {
                    return "mirror-copy " ~ ids ~ values("axis") ~ (a.has("position") ? values("position") : "");
                }
                target = "transform-set " ~ ids;
            }
            auto sx = a.field("scaleX", J(1)), sy = a.field("scaleY", J(1));
            check(abs(sx.get!double) >= 0.001 && abs(sy.get!double) >= 0.001, "Scale magnitude must be at least 0.001.");
            target ~= " " ~ token(sx) ~ " " ~ token(sy) ~ " " ~ token(a.field("degrees", J(0)));
            if (a.has("ids")) target ~= " " ~ token(a.field("dx", J(0))) ~ " " ~ token(a.field("dy", J(0)));
            return target ~ (a.has("pivot") ? values("pivot") : "");
        default: throw new Exception("Unknown Studio tool.");
    }
}

// Intersect the actual path (or an open stroke's centerline) with a
// pixel-center scan. Split a cubic at its extrema before bisection so
// curved edges can cross the same line more than once.
private J[] crossings(ref const Stroke s, bool vertical, double line, uint start, uint length, ref bool uncertain)
{
    J[] hits;
    double normal(Point p) { return (vertical ? p.x : p.y)-line; }
    double bezier(double a, double b, double c, double d, double t)
    {
        const u = 1-t;
        return u*u*u*a + 3*u*u*t*b + 3*u*t*t*c + t*t*t*d;
    }
    void edge(int index, Point p, Point q, Point r, Point end)
    {
        const a = normal(p), b = normal(q), c = normal(r), d = normal(end);
        if (min(a,b,c,d) > 0 || max(a,b,c,d) < 0) return;
        if (a == 0 && b == 0 && c == 0 && d == 0)
        {
            uncertain = true; // Coincident edge has no unique crossing.
            return;
        }
        const u = (d-c)-2*(c-b)+(b-a), v = 2*((c-b)-(b-a)), w = b-a;
        double[] cuts = [0.0];
        void splitAt(double t) { if (t > 0 && t < 1) cuts ~= t; }
        if (!u)
        {
            if (v) splitAt(-w/v);
        }
        else if (v*v >= 4*u*w)
        {
            const root = sqrt(v*v-4*u*w);
            const n = -0.5*(v+(v < 0 ? -root : root));
            const t1 = n/u, t2 = n ? w/n : t1;
            splitAt(min(t1,t2));
            if (t1 != t2) splitAt(max(t1,t2));
        }
        cuts ~= 1.0;
        double last = -1;
        foreach (j; 1 .. cuts.length)
        {
            double lo = cuts[j-1], hi = cuts[j];
            const left = bezier(a,b,c,d,lo), right = bezier(a,b,c,d,hi);
            double t;
            if (abs(left) < 1e-9) t = lo;
            else if (abs(right) < 1e-9) t = hi;
            else
            {
                if ((left < 0) == (right < 0)) continue;
                foreach (iteration; 0 .. 48)
                {
                    const mid = (lo+hi)*0.5;
                    if ((bezier(a,b,c,d,mid) < 0) == (left < 0)) lo = mid;
                    else hi = mid;
                }
                t = (lo+hi)*0.5;
            }
            if (t == last || (t == 1 && s.closed())) continue;
            last = t;
            const at = Point(bezier(p.x,q.x,r.x,end.x,t),bezier(p.y,q.y,r.y,end.y,t));
            const along = vertical ? at.y : at.x;
            if (along < start || along > start+length) continue;
            if (abs((u*t+v)*t+w) < 1e-9) uncertain = true;
            hits ~= obj("edge",index,"t",t,"point",pair(at),"start",pair(p),"outgoing",pair(q),
                        "incoming",pair(r),"end",pair(end));
        }
    }
    if (s.closed())
        foreach (i; 0 .. s.loop.count)
        {
            const p = &s.loop.nodes[i], q = &s.loop.nodes[s.loop.next(i)];
            edge(i,p.anchor,p.outgoing,q.incoming,q.anchor);
        }
    else edge(0,s.a,s.h1,s.h2,s.b);
    return hits;
}

private struct Client
{
    Send send;
    Document* buffer;

    Reply request(string command, uint expected = 0)
    {
        auto body = send(command);
        auto code = take(body);
        auto revision = number(body);
        check(revision != 0);
        check(code == "ok", reason(code));
        check(!expected || revision == expected, reason("stale"));
        return Reply(revision, body);
    }

    J status(uint expected = 0)
    {
        auto r = request("status", expected);
        auto state = take(r.body);
        check(["ready", "paused", "conflict", "invalid", "unavailable", "locked", "page-mismatch"].canFind(state));
        check(take(r.body) == "objects");
        uint objects = number(r.body);
        check(objects <= maxCurves && take(r.body) == "selected");
        uint selected = number(r.body);
        check(take(r.body) == "updates");
        uint updates = number(r.body);
        Page page;
        if (r.body.length)
        {
            check(take(r.body) == "canvas");
            page.width = number(r.body);
            page.height = number(r.body);
        }
        check(page.valid());
        auto result = obj("revision", r.revision, "state", state, "objects", objects, "selected", nullableID(selected),
                          "updates", updates, "canvas", obj("width", page.width, "height", page.height));
        if (state == "page-mismatch")
        {
            check(take(r.body) == "incoming");
            Page incoming;
            incoming.width = number(r.body);
            incoming.height = number(r.body);
            check(incoming.valid() && incoming != page);
            result["incomingCanvas"] = obj("width",incoming.width,"height",incoming.height);
        }
        check(!r.body.length);
        return result;
    }

    J capacity(bool memory, bool gradients)
    {
        import studio.contour : maxNodes;
        import studio.layers : maxLayers;
        import studio.curves : maxStops;
        auto r = request("capacity" ~ (memory ? " history" : "") ~ (gradients ? " gradients" : ""));
        check(take(r.body) == "capacity" && take(r.body) == "objects");
        const objects = number(r.body), objectLimit = number(r.body);
        check(objects <= objectLimit && objectLimit == maxCurves && take(r.body) == "layers");
        const layers = number(r.body), layerLimit = number(r.body);
        check(layers && layers <= layerLimit && layerLimit == maxLayers && take(r.body) == "canvas");
        Page page;
        page.width = number(r.body);
        page.height = number(r.body);
        const edge = number(r.body);
        check(page.valid() && edge == maxPageEdge && take(r.body) == "nodes");
        const peak = number(r.body), limit = number(r.body);
        const full = number(r.body), first = number(r.body);
        check(limit == maxNodes && peak <= limit && (objects || !peak) && full <= objects &&
              (peak == limit) == (full != 0) && (first != 0) == (full != 0));
        check(take(r.body) == "undo");
        const undo = number(r.body);
        check(take(r.body) == "redo");
        const redo = number(r.body);
        check(take(r.body) == "steps");
        const steps = number(r.body);
        check(steps && steps <= int.max && undo <= steps && redo <= steps-undo);
        auto result = obj("revision", r.revision,
                   "objects", obj("used",objects,"limit",objectLimit,"free",objectLimit-objects),
                   "layers", obj("used",layers,"limit",layerLimit,"free",layerLimit-layers),
                   "canvas", obj("width",page.width,"height",page.height,"maxEdge",edge),
                   "closedPaths", obj("mostAnchors",peak,"anchorLimit",limit,
                                      "atLimit",full,"firstAtLimit",nullableID(first)),
                   "undo", undo, "redo", redo, "historyLimit", steps);
        if (memory)
        {
            check(take(r.body) == "history-bytes");
            const used = number(r.body), budget = number(r.body);
            check(used && used <= budget);
            result["historyMemory"] = obj("usedBytes",used,"budgetBytes",budget);
        }
        if (gradients)
        {
            check(take(r.body) == "gradients");
            const most = number(r.body), ceiling = number(r.body);
            const atLimit = number(r.body), firstId = number(r.body);
            check(ceiling == maxStops && most <= ceiling && most != 1 && (!most || peak >= 2) &&
                  atLimit <= objects && (most == ceiling) == (atLimit != 0) &&
                  (atLimit != 0) == (firstId != 0) && firstId != uint.max);
            result["gradients"] = obj("mostStops",most,"stopLimit",ceiling,
                "atLimit",atLimit,"firstAtLimit",nullableID(firstId));
        }
        check(!r.body.length);
        return result;
    }

    ref Stroke read(Reply r)
    {
        if (!buffer) buffer = new Document;
        check(parse(r.body, *buffer) && buffer.count == 1);
        return buffer.items[0];
    }

    J scene(SceneBook book, J args)
    {
        const revision = asUint(args["revision"]);
        auto pose = readPose(request("pose",revision));
        if (args.has("poseRevision"))
            check(pose["poseRevision"] == args["poseRevision"],reason("pose-changed"));
        ubyte[] readBytes(string kind, uint ceiling)
        {
            ubyte[] bytes;
            uint total;
            do
            {
                auto r = request(format!"%s %s %s"(kind,revision,bytes.length),revision);
                check(take(r.body) == kind);
                const n = number(r.body);
                check(n && n <= ceiling && (!total || total == n) && number(r.body) == bytes.length);
                total = n;
                auto part = Base64.decode(r.body);
                check(part.length == min(21000,total-bytes.length));
                bytes ~= part;
            } while (bytes.length < total);
            return bytes;
        }
        import studio.platform.files : maxInput;
        auto raw = readBytes("scene",maxInput);
        auto drawing = new Document;
        check(parse(cast(char[])raw,*drawing));
        auto image = readBytes("overview",128*128*4);
        check(image.length == 128*128*4);
        auto end = readPose(request("pose",revision));
        check(pose == end,reason("pose-changed"));
        check(drawing.layers.page.width == asUint(pose["canvas"]["width"]) &&
              drawing.layers.page.height == asUint(pose["canvas"]["height"]));
        return book.inspect(Scene(drawing,image,pose,revision),args);
    }

    J list(J a)
    {
        auto view = status();
        check(view["state"].str != "paused", reason("paused"));
        auto revision = asUint(view["revision"]);
        auto words = a.field("query", J("")).str.toLower.split;
        const count = asUint(view["objects"]);
        const offset = asUint(a.field("offset", J(0)));
        const limit = asUint(a.field("limit", J(30)));
        // Only a filtered page needs to inspect objects outside the requested range.
        const skip = words.length ? 0 : min(offset, count);
        const end = words.length ? count : min(skip + limit, count);
        J[] matches;
        foreach_reverse (i; count-end .. count-skip)
        {
            auto item = describe(read(request("at " ~ i.to!string, revision)), true);
            auto label = item["name"].str.toLower;
            auto group = item["group"].type == Kind.string ? item["group"].str.toLower : "";
            bool found = true;
            foreach (word; words)
                if (word[0] == '#' ? word != "#" ~ token(item["id"]) :
                    !label.canFind(word) && !group.canFind(word)) found = false;
            if (found)
            {
                item["index"] = i;
                matches ~= item;
            }
        }
        status(revision);
        const total = words.length ? matches.length : count;
        const first = min(offset, total);
        const next = min(first + limit, total);
        return obj("revision", revision, "total", total, "matches", matches[first-skip..next-skip],
                   "nextOffset", next < total ? J(next) : J.init);
    }

    uint allocate(uint revision)
    {
        auto view = status(revision);
        check(view["state"].str == "ready", "Studio is on hold. Wait for the artist.");
        auto count = asUint(view["objects"]);
        check(count < maxCurves, "The drawing is full.");
        if (!count) return 1;
        auto body = send("ids");
        const code = take(body);
        check(number(body) == revision, reason("stale"));
        // Only an explicit rejection of this read permits the pre-118 fallback.
        const legacy = code == "invalid" && !body.length;
        if (!legacy)
        {
            check(code == "ok", reason(code));
            check(take(body) == "ids" && number(body) == count);
        }
        bool[uint] used;
        uint largest;
        foreach (i; 0 .. count)
        {
            auto id = legacy ? read(request("at " ~ i.to!string, revision)).id : number(body);
            check(id && id < uint.max && id !in used);
            used[id] = true;
            largest = max(id, largest);
        }
        check(!body.length);
        uint next = largest < uint.max-1 ? largest+1 : 1;
        while (next in used) ++next;
        return next;
    }

    // The encoder supplies the actual trim origin. Output dimensions
    // alone cannot recover asymmetric transparent margins.
    J framing(ref string data, uint width, uint height, uint w, uint h, Page canvas)
    {
        check(take(data) == "map");
        const id = number(data);
        const x = number(data), y = number(data);
        const sw = number(data), sh = number(data);
        const zoom = take(data).to!double;
        const left = take(data).to!double, top = take(data).to!double;
        const tx = number(data), ty = number(data);
        check(id && PageRegion(x,y,sw,sh).valid(canvas) && zoom > 0 && zoom <= maxPageEdge &&
              left >= -1e-8 && left < w && top >= -1e-8 && top < h &&
              width && height && width <= w && height <= h && tx <= w-width && ty <= h-height);
        return obj("previewId",id,"source",obj("x",x,"y",y,"width",sw,"height",sh),
                   "scale",zoom,"padding",obj("x",left,"y",top),"trimOffset",obj("x",tx,"y",ty),
                   "framePixels",[w,h]);
    }

    J reviewEdit(J a, bool fresh, bool limb = false)
    {
        const revision = asUint(a["revision"]);
        auto command = "review-edit " ~ revision.to!string;
        if (limb)
        {
            auto area = a["region"], ids = a["allowedIds"];
            command = format!"propose-limb %s %s %s %s %s %s %s %s %s %s"(revision,
                asUint(area["x"]),asUint(area["y"]),asUint(area["width"]),asUint(area["height"]),
                asUint(a.field("scale",J(100))),ids.array.length,token(ids),a["mode"].str,asUint(a.field("band",J(50))));
            foreach (name; ["sourceRoot","sourceTip","targetRoot","targetTip"]) command ~= " " ~ coord(a[name]);
        }
        else if (fresh)
        {
            auto area = a["region"], ids = a["allowedIds"];
            string[] changes;
            foreach (change; a["changes"].array)
            {
                const kind = change["kind"].str;
                const move = kind == "move", bend = kind == "bend";
                const fields = bend ? "dx dy edge t" : move ? "dx dy" :
                    change.has("coupling") ? "node position coupling" : "node position";
                check(change.object.length == 2 + fields.split.length, "Check the fields for this correction.");
                foreach (field; fields.split) check(change.has(field), "Missing correction field " ~ field);
                changes ~= editCommand(move || bend ? kind : "point",change);
            }
            command = format!"propose-edit %s %s %s %s %s %s %s %s %s %s"(revision,
                asUint(area["x"]),asUint(area["y"]),asUint(area["width"]),asUint(area["height"]),
                asUint(a.field("scale",J(100))),ids.array.length,token(ids),changes.length,changes.join(" | "));
        }
        auto r = request(command,revision);
        check(take(r.body) == "proposed");
        const ticket = number(r.body), scale = number(r.body), pixels = number(r.body);
        check(ticket && (scale == 100 || scale == 200 || scale == 400) && pixels);
        PageRegion readRegion()
        {
            auto box = PageRegion(number(r.body),number(r.body),number(r.body),number(r.body));
            check(box.valid(Page(maxPageEdge,maxPageEdge)));
            return box;
        }
        J rectangle(PageRegion box)
        {
            return obj("x",box.x,"y",box.y,"width",box.width,"height",box.height);
        }
        const outer = readRegion(), bounds = readRegion();
        check(bounds.x >= outer.x && bounds.y >= outer.y && bounds.x + bounds.width <= outer.x + outer.width &&
              bounds.y + bounds.height <= outer.y + outer.height && pixels <= bounds.width*bounds.height);
        auto changed = readIDs(r.body);
        check(changed.length > 0);
        const w = outer.width*(scale/100), h = outer.height*(scale/100);
        check(w <= maxPageEdge && h <= maxPageEdge);
        J[] images;
        foreach (side; ["before","after"])
        {
            auto prefix = format!"edit-image %s %s %s "(revision,ticket,side);
            auto first = request(prefix ~ "0",revision);
            images ~= readPng(first,w,h,false,obj("revision",revision),prefix,Page.init)["image"];
        }
        return obj("revision",revision,"proposalId",ticket,"scale",scale,"pixels",[w,h],
            "region",rectangle(outer),"changedBounds",rectangle(bounds),"changedIds",changed,
            "changedPixels",pixels,"imageOrder",["before","after"],"image",images);
    }

    J resolveEdit(J a)
    {
        const rev = asUint(a["revision"]), ticket = asUint(a["proposalId"]);
        auto action = a["action"].str;
        auto r = request(format!"resolve-edit %s %s %s"(rev,ticket,action));
        if (action == "discard") check(r.body == "discarded" && r.revision == rev);
        else check(r.body == "saved" && r.revision == (rev == uint.max ? 1 : rev+1));
        return obj("revision",r.revision,"proposalId",ticket,"result",r.body);
    }

    J checkSeam(J a)
    {
        const revision = asUint(a["revision"]);
        const x = asUint(a["x"]), y = asUint(a["y"]), length = asUint(a["length"]);
        const vertical = a["axis"].str == "vertical";
        const origin = vertical ? y : x;
        const line = (vertical ? x : y)+0.5;
        auto ids = a["ids"];
        check(ids[0] != ids[1],"Choose two distinct paths.");
        auto r = request(format!"check-seam %s %s %s %s %s %s"(revision,token(ids),x,y,a["axis"].str,length),revision);
        check(take(r.body) == "seam");
        const observed = take(r.body);
        const lo = number(r.body), hi = number(r.body);
        const empty = number(r.body), opaque = number(r.body);
        check(["gap","touch","overlap","unresolved"].canFind(observed) && lo >= origin &&
              lo <= hi && hi <= origin+length && empty <= hi-lo && opaque <= hi-lo-empty);
        auto intent = a.field("intent",J("unknown")).str;
        bool uncertain = observed == "unresolved";
        J[] parts;
        foreach (id; ids.array)
        {
            const key = number(r.body), runs = number(r.body);
            const first = number(r.body), after = number(r.body), partial = number(r.body);
            check(key == asUint(id) && runs <= length && partial <= 1 &&
                  (runs ? first >= origin && after > first && after <= origin+length : !first && !after));
            const left = take(r.body).to!double, top = take(r.body).to!double;
            const right = take(r.body).to!double, bottom = take(r.body).to!double;
            check(left <= right && top <= bottom);
            auto s = read(request("get " ~ key.to!string,revision));
            check(s.id == key);
            auto hits = crossings(s,vertical,line,origin,length,uncertain);
            const effects = s.layerMask != Mask.none || s.clipBase || s.layerOpacity < 100 || s.layerBlend != Blend.normal;
            if (partial || effects || runs != 1) uncertain = true;
            parts ~= obj("id",key,"name",s.label.toUTF8,"layer",s.layer,"group",s.groupName.length ? J(s.groupName.toUTF8) : J.init,
                         "runs",runs,"span",runs ? J([first,after]) : J.init,"partial",partial != 0,
                         "layerEffects",effects,"bounds",obj("upperLeft",[left,top],"lowerRight",[right,bottom]),
                         "crossings",hits);
        }
        check(!r.body.length);
        const assessment = uncertain || intent == "unknown" ? "review" : intent == observed ? "as-expected" : "mismatch";
        return obj("revision",revision,"axis",a["axis"],"line",line,"start",[x,y],"length",length,
                   "observed",observed,"intent",intent,"assessment",assessment,"paths",parts,
                   "interval",observed == "unresolved" ? J.init : J([lo,hi]),
                   "composite",obj("span",[lo,hi],"empty",empty,"opaque",opaque,"partial",hi-lo-empty-opaque));
    }

    J inspectPixel(J a)
    {
        const revision = asUint(a["revision"]), ticket = asUint(a["previewId"]);
        const x = asUint(a["x"]), y = asUint(a["y"]);
        const offset = asUint(a.field("offset",J(0)));
        auto r = request(format!"inspect-pixel %s %s %s %s %s"(revision,ticket,x,y,offset),revision);
        check(take(r.body) == "pixel" && number(r.body) == ticket);
        const dx = take(r.body).to!double, dy = take(r.body).to!double;
        const alpha = number(r.body);
        const state = take(r.body);
        const count = number(r.body);
        check(abs(dx) <= 1e8 && abs(dy) <= 1e8 && alpha <= 255 && count <= maxCurves &&
              (!offset || offset < count) && number(r.body) == offset);
        check(alpha ? state == "ambiguous" || (state == "single" && count == 1) :
                      !count && (state == "padding" || state == "transparent"));
        J[] hits;
        foreach (i; offset .. min(count,offset+96))
        {
            const id = number(r.body), layer = number(r.body), maskFor = number(r.body);
            const mask = take(r.body);
            const clip = number(r.body);
            const blend = take(r.body);
            const opacity = number(r.body), coverage = number(r.body);
            check(id && id < uint.max && layer && layer < uint.max && maskNames[].canFind(mask) &&
                  blendNames[].canFind(blend) && opacity && opacity <= 100 && coverage && coverage <= 255);
            check(r.body.length >= 2 && r.body[0] == '"');
            size_t end = 1;
            while (end < r.body.length && r.body[end] != '"') ++end;
            check(end < r.body.length && (end+1 == r.body.length || r.body[end+1] == ' '));
            auto group = r.body[1..end];
            r.body = end+1 == r.body.length ? null : r.body[end+2..$];
            hits ~= obj("id",id,"layer",layer,"group",group.length ? J(group) : J.init,
                        "maskFor",nullableID(maskFor),"layerMask",mask,"clipBase",nullableID(clip),
                        "layerBlend",blend,"layerOpacity",opacity,"pathAlpha",coverage);
        }
        check(!r.body.length);
        const next = offset+hits.length;
        return obj("revision",revision,"previewId",ticket,"pixel",[x,y],"document",[dx,dy],
                   "state",state,"artAlpha",alpha,"count",count,"contributors",hits,
                   "nextOffset",next < count ? J(cast(uint)next) : J.init);
    }

    J preview(J a)
    {
        const fit = a.has("output");
        const byWidth = a.has("pixelWidth"), byHeight = a.has("pixelHeight");
        check(!fit || !(a.has("scale") || a.has("crop") || byWidth || byHeight),
              "Choose output dimensions or a scaled crop.");
        check(!(byWidth && byHeight) && (!(byWidth || byHeight) || !a.has("scale")),
              "Choose only one of scale, pixelWidth and pixelHeight.");
        const trim = a.field("trim",J(false)).boolean;
        const isolate = a.has("isolate");
        auto background = a.field("background", J(fit || trim || isolate ? "transparent" : "white")).str;
        check(!trim || background == "transparent","Trimming requires a transparent background.");
        check(!isolate || !a.has("variants"),"Inspect the current component separately from expression alternatives.");
        check((isolate || a.has("variants")) == a.has("revision"),"Supply revision with isolate or variants.");
        auto current = status();
        const revision = asUint(current["revision"]);
        if (a.has("revision")) check(asUint(a["revision"]) == revision,reason("stale"));
        auto canvas = current["canvas"];
        auto fullWidth = asUint(canvas["width"]), fullHeight = asUint(canvas["height"]);
        uint w, h;
        string command;
        auto result = obj("revision",revision, "background",background);
        if (fit)
        {
            auto output = a["output"];
            w = asUint(output["width"]);
            h = asUint(output["height"]);
            auto anchor = output.field("anchor",J("center")).str;
            command = format!"preview-map fit %s %s %s %s"(w,h,anchor,background);
            result["output"] = obj("width",w,"height",h,"anchor",anchor);
        }
        else
        {
            auto crop = a.field("crop", obj("x", 0, "y", 0, "width", fullWidth, "height", fullHeight));
            auto scale = byWidth ? RegionScale(asUint(a["pixelWidth"]),RegionScale.Unit.width) :
                         byHeight ? RegionScale(asUint(a["pixelHeight"]),RegionScale.Unit.height) :
                         RegionScale(asUint(a.field("scale", J(50))));
            auto x = asUint(crop["x"]), y = asUint(crop["y"]);
            auto width = asUint(crop["width"]), height = asUint(crop["height"]);
            const page = Page(fullWidth,fullHeight);
            const region = PageRegion(x,y,width,height);
            check(region.valid(page),"Keep the crop inside the current page.");
            const pixels = region.pixels(page,scale);
            check(pixels.valid(),"Keep each output dimension at or below 8192 pixels before trimming.");
            w = pixels.width;
            h = pixels.height;
            const prefix = byWidth ? "width " : byHeight ? "height " : "";
            command = format!"preview-map %s %s %s %s %s%s %s"(x,y,width,height,prefix,scale.value,background);
            result["crop"] = crop;
            result[byWidth ? "pixelWidth" : byHeight ? "pixelHeight" : "scale"] = scale.value;
        }
        if (trim)
        {
            command ~= " trim";
            result["trim"] = true;
        }
        if (a.field("grayscale",J(false)).boolean)
        {
            command ~= " grayscale";
            result["grayscale"] = true;
        }
        if (isolate)
        {
            auto part = a["isolate"];
            command = format!"preview-isolate %s %s %s %s"(revision,part["kind"].str,asUint(part["id"]),
                                                              command["preview-map ".length..$]);
            result["isolate"] = part;
        }
        else if (a.has("variants"))
        {
            auto ids = a["variants"];
            command = format!"preview-map-variants %s %s %s %s"(revision,ids.array.length,
                                                                token(ids),command["preview-map ".length..$]);
            result["variants"] = ids;
        }
        auto r = request(command,revision);
        return readPng(r,w,h,trim,result,"",Page(fullWidth,fullHeight));
    }

    private J readPng(Reply r, uint w, uint h, bool trim, J result, string continuation, Page page)
    {
        const frameW = w, frameH = h;
        uint size;
        ubyte[] png;
        for (;;)
        {
            check(take(r.body) == "png");
            const width = number(r.body), height = number(r.body);
            if (trim && !size)
            {
                check(width && height && width <= w && height <= h);
                w = width;
                h = height;
            }
            check(width == w && height == h);
            uint total = number(r.body);
            if (!size) size = total;
            check(size > 32 && size <= 8*1024*1024 && size == total && number(r.body) == png.length);
            if (!png.length && !continuation.length)
                result["mapping"] = framing(r.body,w,h,frameW,frameH,page);
            auto block = Base64.decode(r.body);
            check(block.length == min(6000, total-png.length) && Base64.encode(block) == r.body);
            png ~= block;
            if (png.length == total) break;
            r = request(continuation.length ? continuation ~ png.length.to!string :
                format!"preview-next %s %s"(r.revision, png.length), r.revision);
        }
        check(png[0..8] == cast(const(ubyte)[])"\x89PNG\r\n\x1a\n" &&
              bigEndianToNative!uint(png[16..20]) == w && bigEndianToNative!uint(png[20..24]) == h &&
              png[$-8..$-4] == cast(const(ubyte)[])"IEND");
        result["pixels"] = [w,h];
        result["image"] = Base64.encode(png);
        return result;
    }
}

J callTool(Send send, J tool, J args, SceneBook scenes)
{
    validate(tool["inputSchema"], args);
    auto name = tool["name"].str["studio_".length..$];
    auto client = Client(send);
    switch (name)
    {
        case "scene": return client.scene(scenes,args);
        case "status": return client.status();
        case "pose": return readPose(client.request("pose"));
        case "pose_face":
        case "pose_head":
        {
            const action = args["action"].str;
            const face = name == "pose_face";
            auto line = token(args["revision"]) ~ (face ? " pose-face " : " pose-head ") ~
                        token(args["poseRevision"]) ~ " " ~ action;
            bool any;
            foreach (key; face ? featureKeys[] : headKeys[]) if (args.has(key))
            {
                line ~= " " ~ key ~ " " ~ token(args[key]);
                any = true;
            }
            check(any == (action == "set"),"Specify fields with set only. Omit settings for add or remove.");
            return readPose(client.request(line,asUint(args["revision"])));
        }
        case "pose_view":
        {
            check(args.has("pitch") || args.has("perspective"),"Specify pitch or perspective or both.");
            auto line = token(args["revision"]) ~ " pose-view " ~ token(args["poseRevision"]);
            if (args.has("pitch")) line ~= " pitch " ~ token(args["pitch"]);
            if (args.has("perspective")) line ~= " perspective " ~ token(args["perspective"]);
            return readPose(client.request(line,asUint(args["revision"])));
        }
        case "pose_contact":
        {
            auto line = token(args["revision"]) ~ " pose-contact " ~ token(args["poseRevision"]) ~ " " ~ args["side"].str;
            bool any;
            foreach (key; contactFields) if (args.has(key))
            {
                line ~= " " ~ key ~ " " ~ token(args[key]);
                any = true;
            }
            check(any,"Specify at least one card, shoe, depth or roll setting.");
            return readPose(client.request(line,asUint(args["revision"])));
        }
        case "pose_hand_shape":
        case "pose_thumbs":
        case "pose_finger_bends":
        case "pose_fingers":
        case "pose_bases":
        case "pose_palms":
        case "pose_forms":
        {
            const action = args["action"].str;
            const shape = name == "pose_hand_shape";
            const thumbs = name == "pose_thumbs";
            const turns = name == "pose_finger_bends";
            const fingers = name == "pose_fingers";
            const bases = name == "pose_bases";
            const hands = shape || thumbs || turns || fingers || bases || name == "pose_palms";
            const command = shape ? " pose-hand-shape " : thumbs ? " pose-thumbs " : turns ? " pose-finger-bends " : fingers ? " pose-fingers " : bases ? " pose-bases " : hands ? " pose-palms " : " pose-forms ";
            auto line = token(args["revision"]) ~ command ~ token(args["poseRevision"]) ~ " " ~ action;
            bool any;
            const fields = shape ? shapeFields[] : thumbs ? thumbFields[] : turns ? fingerBendFields[] : fingers ? fingerFields[] :
                           bases ? baseFields[] : hands ? palmFields[] : fieldKeys[];
            foreach (key; fields) if (args.has(key))
            {
                line ~= " " ~ key ~ " " ~ token(args[key]);
                any = true;
            }
            check(any == (hands ? palmKeys[] : formKeys[]).canFind(action),
                  hands ? "Set hand fields with left or right only. Omit settings for add or remove." :
                  "Send one or more dimensions or turn with ribs or pelvis. Omit settings for add or remove.");
            return readPose(client.request(line,asUint(args["revision"])));
        }
        case "pose_proportions":
        {
            auto line = token(args["revision"]) ~ " pose-proportions " ~ token(args["poseRevision"]);
            bool any;
            foreach (key; measureKeys) if (args.has(key))
            {
                line ~= " " ~ key ~ " " ~ token(args[key]);
                any = true;
            }
            check(any,"Specify at least one of shoulders, hips or torso in document pixels.");
            return readPose(client.request(line,asUint(args["revision"])));
        }
        case "pose_feet":
        {
            const action = args["action"].str;
            const mark = footKeys[FootAction.leftHeel .. FootAction.floor].canFind(action);
            check(args.has("position") == mark && (mark || !args.has("pair")) &&
                  args.has("floorY") == (action == "floor"),
                  "Use floorY only with floor and position with optional pair only for a named heel or toe.");
            auto line = token(args["revision"]) ~ " pose-feet " ~ token(args["poseRevision"]) ~ " " ~ action;
            if (mark) line ~= " " ~ coord(args["position"]) ~ (args.field("pair",J(false)).boolean ? " pair" : "");
            if (action == "floor") line ~= " " ~ token(args["floorY"]);
            return readPose(client.request(line,asUint(args["revision"])));
        }
        case "pose_move":
            const single = args.field("single",J(false)).boolean;
            check(!single || (!args.has("motion") && !args.has("bend")),"Omit motion and bend with single.");
            auto command = token(args["revision"]) ~ " pose-move " ~ token(args["poseRevision"]) ~
                " " ~ args["joint"].str ~ " " ~ coord(args["position"]) ~ " " ~
                (single ? "single" : args.field("motion",J("branch")).str);
            if (args.has("bend"))
            {
                auto rule = args["bend"];
                auto side = rule.field("side",J("auto")).str;
                auto cap = rule.field("maxDegrees",J(0));
                check(asUint(cap)%15 == 0 && (side != "auto" || asUint(cap)),
                      "Choose a bend side or a nonzero limit in 15 degree steps.");
                command ~= " bend " ~ rule["joint"].str ~ " " ~ side ~ " " ~ token(cap);
            }
            return readPose(client.request(command,asUint(args["revision"])));
        case "capacity": return client.capacity(args.field("historyMemory",J(false)).boolean,
                                                args.field("gradients",J(false)).boolean);
        case "guides":
            const eyeCenters = args.field("eyeCenters",J(false)).boolean;
            const includeFace = eyeCenters || args.field("face",J(false)).boolean;
            const query = eyeCenters ? "guides eyes" : includeFace ? "guides face" : "guides";
            return guides(client.request(query),includeFace,eyeCenters);
        case "layers": return layerList(client.request("layers"));
        case "selection": return selection(client.request("selection"));
        case "measure":
            const total = args["ids"].array.length;
            auto size = client.request("bounds " ~ total.to!string ~ " " ~ token(args["ids"]));
            check(take(size.body) == "bounds");
            auto input = Reader(size.body);
            const first = input.point(), last = input.point();
            input.skip();
            check(!input.failed && input.pos == input.text.length && first.x <= last.x && first.y <= last.y);
            return obj("revision",size.revision,"ids",args["ids"],"upperLeft",pair(first),"lowerRight",pair(last),
                "center",pair(Point((first.x+last.x)/2,(first.y+last.y)/2)),
                "width",last.x-first.x,"height",last.y-first.y);
        case "find_color":
            auto matches = client.request("find-color " ~ args["channel"].str ~ " " ~ args["color"].str);
            check(take(matches.body) == "matches");
            return obj("revision",matches.revision,"ids",readIDs(matches.body));
        case "brushes": return brushes(client.request("brushes"));
        case "palette":
            auto page = args["palette"].str;
            return palette(client.request("palette " ~ page), page);
        case "objects": return client.list(args);
        case "get":
            auto r = client.request("get " ~ token(args["id"]));
            return obj("revision", r.revision, "object", describe(client.read(r), false));
        case "sample":
            auto pixel = client.request("sample " ~ pixelFields(args));
            check(take(pixel.body) == "pixel");
            auto color = take(pixel.body);
            auto alpha = number(pixel.body);
            check(!pixel.body.length && alpha <= 255 && (alpha ? isRGB(color) : color == "none"));
            return obj("revision", pixel.revision, "x", args["x"], "y", args["y"],
                       "background", args.field("background", J("transparent")),
                       "color", alpha ? J(color) : J.init, "alpha", alpha);
        case "preview": return client.preview(args);
        case "inspect_pixel": return client.inspectPixel(args);
        case "propose_edit": scenes.checkProposal(args); return client.reviewEdit(args,true);
        case "propose_limb": scenes.checkProposal(args); return client.reviewEdit(args,true,true);
        case "review_edit": return client.reviewEdit(args,false);
        case "resolve_edit": return client.resolveEdit(args);
        case "check_seam": return client.checkSeam(args);
        case "show_variants":
            auto choices = args["layers"];
            const inspected = asUint(args["revision"]);
            auto proposal = client.request(format!"show-variants %s %s %s"(inspected,choices.array.length,
                                                                          token(choices)),inspected);
            check(proposal.body == "shown" || proposal.body == "unchanged");
            return obj("result",proposal.body,"revision",proposal.revision,"layers",choices);
        default: break;
    }

    uint revision = asUint(args["revision"]);
    J target = args.field("id");
    string command;
    if (name == "create_curve" || name == "create_shape" || name == "create_primitive")
    {
        // Validate geometry before allocating an ID. Use one revision for every read and the final put.
        bool shape = name != "create_curve";
        auto body = record(args, shape);
        target = J(client.allocate(revision));
        command = (shape ? "put shape " : "put curve ") ~ token(target) ~ " " ~ body;
    }
    else command = editCommand(name, args);
    if (args.has("layer") && name != "layer") command = "on " ~ token(args["layer"]) ~ " " ~ command;

    auto saved = client.request(revision.to!string ~ " " ~ command);
    if ((name == "parts" && args["action"].str == "create") || name == "pencil" || name == "brush_stroke" || (name == "erase" && saved.body != "unchanged"))
    {
        check(take(saved.body) == (name == "erase" ? "erased" : "pencil"));
        const n = number(saved.body);
        if (name == "erase") check(n <= maxCurves);
        else if (centeredSymmetry(args))
        {
            const sectors = sectorCount(args);
            const rotations = sectors/2;
            check(n && n <= maxCurves && ((n % sectors == 0 && n / sectors <= 128) ||
                (args["symmetry"].str == "kaleidoscope" && n % rotations == 0 && n / rotations <= 128)));
        }
        else check(n && n <= (args.has("symmetry") ? 256 : 128));
        uint[] ids;
        foreach (i; 0 .. n)
        {
            const id = number(saved.body);
            check(id && id < uint.max && !ids.canFind(id));
            ids ~= id;
        }
        check(saved.body == "saved");
        return obj("revision", saved.revision, "result", "saved", "ids", ids);
    }
    const layersCopied = name == "layer" &&
        (args["action"].str == "duplicate" || args["action"].str == "duplicate-folder");
    const repeats = name == "repeat_grid" || name == "repeat_ring";
    if (name == "mirror_copy" || name == "copy_view" || repeats || layersCopied)
    {
        check(take(saved.body) == (layersCopied ? "layer-copies" : "copies"));
        const count = number(saved.body);
        if (layersCopied) check(count && count <= 8);
        else if (repeats)
        {
            const total = name == "repeat_grid" ? asUint(args["columns"])*asUint(args["rows"]) : asUint(args["count"]);
            check(count == (total-1)*args["ids"].array.length && count < maxCurves);
        }
        else check(count == args["ids"].array.length);
        J[] copies;
        foreach (i; 0 .. count)
        {
            const source = number(saved.body);
            const id = number(saved.body);
            check(source && source < uint.max && id && id < uint.max && source != id);
            if (!layersCopied)
            {
                bool requested;
                foreach (ref item; args["ids"].array)
                {
                    if (asUint(item) == source) requested = true;
                    check(asUint(item) != id);
                }
                check(requested);
            }
            if (repeats && i >= args["ids"].array.length)
                check(source == asUint(copies[i%args["ids"].array.length]["source"]));
            foreach (ref pair; copies)
                check(((repeats && i >= args["ids"].array.length) || source != asUint(pair["source"])) &&
                      source != asUint(pair["id"]) && id != asUint(pair["source"]) && id != asUint(pair["id"]));
            copies ~= obj("source", source, "id", id);
        }
        check(saved.body == "saved");
        return obj("revision", saved.revision, "result", "saved", "copies", copies);
    }
    check(saved.body == "saved" || saved.body == "unchanged");
    auto result = obj("revision", saved.revision, "result", saved.body);
    if (name == "canvas" || name == "resize_canvas")
    {
        if (name == "resize_canvas")
        {
            result["anchor"] = args["anchor"];
            result["fit"] = args.field("fit",J(false));
        }
        result["canvas"] = obj("width",args["width"],"height",args["height"]);
        return result;
    }
    if (args.has("layer")) result["layer"] = args["layer"];
    if (name == "match_stops" || name == "match_appearance") result["source"] = args["source"];
    if (name == "align_objects" || name == "match_size") result["reference"] = args["reference"];
    if (args.has("ids")) result["ids"] = args["ids"];
    else if (name != "layer") result["id"] = target;
    if (name == "group") result["group"] = args["group"].str.length ? args["group"] : J.init;
    return result;
}
