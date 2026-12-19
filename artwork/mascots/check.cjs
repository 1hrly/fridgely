const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const CanvasKit = require("canvaskit-wasm/full");

const app = path.resolve(__dirname, "../../ios/Fridgely");
const views = path.join(app, "Views");
const size = 160;

// Strip props, clothing and faces so they cannot bridge a gap at a wrist or ankle.
function skeleton(shape) {
    if (["Grip", "Wave", "Sneaker", "Shell"].includes(shape.nm)) return true;
    if (shape.nm === "Stroke") return shape.it.some(item => item.ty === "st" && item.w.k === 18);
    if (shape.ty !== "gr") return shape.ty === "tr";
    shape.it = shape.it.filter(skeleton);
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
        for (const [part, [source, expected]] of Object.entries(passes)) {
            const animation = kit.MakeAnimation(source);
            let restingSoles;
            for (let frame = clip.ip; frame < clip.op; frame++) {
                animation.seekFrame(frame);
                canvas.clear(kit.TRANSPARENT);
                animation.render(canvas, kit.LTRBRect(0, 0, size, size));
                const pixels = canvas.readPixels(0, 0, format);
                const label = `${name} ${part} frame ${frame}`;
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
