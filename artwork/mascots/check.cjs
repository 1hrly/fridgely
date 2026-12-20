const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const CanvasKit = require("canvaskit-wasm/full");

const app = path.resolve(__dirname, "../../ios/Fridgely");
const views = path.join(app, "Views");
const size = 160;

// Count app assignments, excluding the playback registry, the scan fixture's
// mock photo and the Ask tab's icon comparison and entrance order.
function checkAssignments(files) {
    const source = fs.readdirSync(app, {recursive:true})
        .filter(file => file.endsWith(".swift"))
        .map(file => fs.readFileSync(path.join(app, file), "utf8"))
        .join("\n")
        .replace(/\.fridge\w+: "Fridge\w+",/g, "")
        .replace('current == "ScanMiss" ? .fridgePlate', "")
        .replace("icon == .fridgeAssistant", "")
        .replace(".iconRecipes, .fridgeAssistant]", "");
    const stills = new Map();
    for (const file of files) {
        const name = path.basename(file, ".json");
        const still = fs.readFileSync(path.join(app, "Assets.xcassets", "Mascots", name+".imageset", name+".svg"), "utf8");
        assert(!stills.has(still), `${name} duplicates ${stills.get(still)}`);
        stills.set(still, name);
        if (name === "FridgeCatch") continue; // Direct one-shot playback.
        const resource = "fridge" + name.slice(6);
        const uses = source.match(new RegExp("\\." + resource + "\\b", "g")) ?? [];
        assert.equal(uses.length, 1, `${name} must have exactly one app assignment`);
    }
}

// Strip props, clothing and faces so they cannot bridge a gap at a wrist or ankle.
function skeleton(shape) {
    if (["Grip", "Wave", "Sneaker", "Shell"].includes(shape.nm)) return true;
    if (shape.nm === "Stroke") return shape.it.some(item => item.ty === "st" && item.w.k === 18);
    if (shape.ty !== "gr") return shape.ty === "tr";
    shape.it = shape.it.filter(skeleton);
    return shape.it.some(item => item.ty !== "tr");
}

// Preserve the torso and pan transforms but render only the tossed food.
// The chef's mouth ends above the artboard midpoint.
function vegetables(shape) {
    if (shape.nm === "Sauté" || shape.ty === "tr") return true;
    if (shape.ty !== "gr") return false;
    shape.it = shape.it.filter(vegetables);
    return shape.it.some(item => item.ty !== "tr");
}

// Count solid islands, ignoring antialiasing at the edge of a silhouette.
function islands(pixels) {
    let count = 0;
    for (let start = 3; start < pixels.length; start += 4) {
        if (pixels[start] !== 255) continue;
        count++;
        const stack = [start];
        while (stack.length) {
            const i = stack.pop();
            if (!(pixels[i] >= 100)) continue;
            pixels[i] = 0;
            stack.push(i - 4, i + 4, i - size * 4, i + size * 4);
        }
    }
    return count;
}

async function check() {
    const kit = await CanvasKit();
    const surface = kit.MakeSurface(size, size);
    const canvas = surface.getCanvas();
    const format = {width:size, height:size, colorType:kit.ColorType.RGBA_8888,
        alphaType:kit.AlphaType.Unpremul, colorSpace:kit.ColorSpace.SRGB};
    const mark = fs.readFileSync(path.join(views, "FridgeMark.swift"), "utf8");
    const files = fs.readdirSync(path.join(app, "Animations")).filter(f => /^Fridge.*\.json$/.test(f));
    checkAssignments(files);
    let frames = 0;
    for (const file of files) {
        const name = path.basename(file, ".json");
        assert(mark.includes(`.fridge${name.slice(6)}: "${name}"`), `${name} has no playback mapping`);
        const data = fs.readFileSync(path.join(app, "Animations", file), "utf8");
        const clip = JSON.parse(data);
        for (const layer of clip.layers) layer.shapes = layer.shapes.filter(skeleton);
        clip.layers = clip.layers.filter(layer => layer.shapes.length);
        const rig = JSON.stringify(clip);
        assert.equal(rig.match(/"nm":"Sneaker"/g)?.length, 2, `${name}: shoes`);
        assert.equal(rig.match(/"nm":"(Grip|Wave)"/g)?.length, 2, `${name}: hands`);
        // Hands can cover hips. Isolate the arms and legs separately, keeping
        // their parent transforms, then check that both pairs meet the body.
        const without = (...groups) => JSON.stringify(clip, (_, value) =>
            Array.isArray(value) ? value.filter(item => !groups.includes(item.nm)) : value);
        const passes = {art:[data, null], body:[rig, 1],
            arms:[without("Shell", "Stride"), 2], legs:[without("Cabinet"), 2]};
        if (name === "FridgeChef") {
            const food = JSON.parse(data);
            for (const layer of food.layers) layer.shapes = layer.shapes.filter(vegetables);
            passes.food = [JSON.stringify(food), null];
        }
        for (const [part, [source, expected]] of Object.entries(passes)) {
            const animation = kit.MakeAnimation(source);
            let restingSoles;
            for (let frame = clip.ip; frame < clip.op; frame++) {
                animation.seekFrame(frame);
                canvas.clear(kit.TRANSPARENT);
                animation.render(canvas, kit.LTRBRect(0, 0, size, size));
                const pixels = canvas.readPixels(0, 0, format);
                const label = `${name} ${part} frame ${frame}`;
                if (part === "food") {
                    const top = pixels.findIndex((value, i) => i % 4 === 3 && value >= 128);
                    assert(top >= 4 * size * (size / 2), label + ": missing food or overlap with face");
                    continue;
                }
                if (!expected) assert(pixels[4 * (size * size * (name === "FridgeCatch" ? 0.85 : 0.5) + size / 2) + 3], `${label}: empty`);
                for (let i = 0; i < size; i++) {
                    const top = 4 * i + 3, left = 4 * size * i + 3;
                    assert(!(pixels[top] || pixels[left] || pixels[top + 4 * size * (size - 1)] ||
                        pixels[left + 4 * (size - 1)]), `${label}: clipped at edge`);
                }
                if (part === "legs") {
                    // Compare the bottom pixel of each shoe, allowing a free leg to swing.
                    const soles = [0, size / 2].map(start => {
                        for (let y = size - 1; y >= 0; y--)
                            for (let x = start; x < start + size / 2; x++)
                                if (pixels[4 * (y * size + x) + 3] >= 128) return y;
                        assert.fail(label + ": missing shoe");
                    });
                    restingSoles ??= soles;
                    if (["FridgeBirthday", "FridgeChampion", "FridgePulse", "FridgeWelcome"].includes(name))
                        assert.deepEqual(soles, restingSoles, label + ": feet moved off the ground");
                    else assert.equal(Math.max(...soles), Math.max(...restingSoles), label + ": lost support");
                }
                if (expected) assert.equal(islands(pixels), expected, `${label}: disconnected or crossed limbs`);
                else frames++;
            }
            animation.delete();
        }
    }
    surface.dispose();
    console.log(`${files.length} clips, ${frames} frames: connected limbs and no clipping`);
}

check();
