// Serve the built nexperience site locally before running this exporter.
// node tools/export_nexperience_landmarks.mjs /path/to/nexperience http://localhost:5187 /tmp/captures
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';

const [source, base, output] = process.argv.slice(2);
if (!source || !base || !output) throw new Error('Expected nexperience directory, local web URL, and capture directory');
const { chromium } = await import(pathToFileURL(resolve(source, 'node_modules/playwright-core/index.mjs')));
const exporter = await readFile(resolve(source, 'scripts/vendor/GLTFExporter.js'), 'utf8');
const terrain = JSON.parse(await readFile(new URL('../data/terrain.json', import.meta.url), 'utf8'));
await mkdir(output, { recursive: true });
const browser = await chromium.launch({
  channel: 'chrome',
  args: process.platform === 'darwin' ? ['--use-angle=metal'] : ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
});
try {
  const page = await browser.newPage({ viewport: { width: 1152, height: 720 } });
  page.on('pageerror', (error) => console.error(error.message));
  page.on('response', (response) => { if (!response.ok() && response.status() !== 304) console.error(response.status(), response.url()); });
  await page.route('**/vendor/three.module.js', async (route) => {
    const response = await route.fetch();
    const body = (await response.text()).replace(
      'this.render = function ( scene, camera ) {',
      '$&\nif (scene.isScene && scene.children.length > 20) { window.__landmarkScene = scene; window.__landmarkRenderer = this; }',
    );
    await route.fulfill({ response, body });
  });
  await page.route('**/__capture/GLTFExporter.js', (route) =>
    route.fulfill({ contentType: 'text/javascript', body: exporter }),
  );

  const builders = {
    'ratnapark': ['addRatnapark', 'ratna'],
    'ranipokhari': ['addRanipokhari', 'rani'],
    'tundikhel': ['addTundikhelFeatures', 'tundikhel'],
    'dharahara-precinct': ['addDharaharaPrecinct', 'dharahara'],
    'basantapur-district': ['addBasantapurDistrict', 'district'],
    'central-place-details': ['addGhantaghar', 'ghantaghar'],
  };
  for (const [module, [fn, label]] of Object.entries(builders)) {
    await page.route(`**/${module}.js`, async (route) => {
      const response = await route.fetch();
      const body = (await response.text()).replace(`export function ${fn}(`, `function capturedBuilder(`);
      if (!body.includes('function capturedBuilder(')) throw new Error(`Could not instrument ${fn}`);
      await route.fulfill({ response, body: body + `
export function ${fn}(options) {
  const scene = options.scene;
  const previous = new Set(scene.children);
  const start = options.colliders?.length ?? 0;
  const result = capturedBuilder(options);
  if ('${label}' === 'ratna') {
    window.__landmarkTreeColliders = options.colliders.slice(start).filter(shape => shape.r === 0.32);
  }
  const captures = window.__landmarkObjects ??= {};
  captures.${label} = scene.children.filter(child => !previous.has(child)).map(child => {
    child.updateWorldMatrix(true, true);
    const snapshot = child.clone(true);
    snapshot.matrix.copy(child.matrixWorld);
    snapshot.matrixAutoUpdate = false;
    return snapshot;
  });
  return result;
}` });
    });
  }
  await page.goto(`${base}/places/basantapur/?quality=high&festival=none`, { waitUntil: 'domcontentloaded' });
  const progress = setInterval(async () => {
    try {
      console.log(await page.evaluate(() => ({
        loading: document.getElementById('loading')?.textContent,
        captured: Object.keys(window.__landmarkObjects || {}),
        rendered: Boolean(window.__landmarkScene),
      })));
    } catch { /* The page may close between polling and evaluation. */ }
  }, 12000).unref();
  await page.waitForFunction(() => !document.getElementById('loading') && window.__landmarkScene &&
    window.__landmarkObjects?.tundikhel, null, { timeout: 240000 });
  clearInterval(progress);
  console.log('Web scene loaded');
  const trees = await page.evaluate(() => window.__landmarkTreeColliders);
  if (!trees?.length) throw new Error('No Ratna Park tree colliders captured');
  const metresPerLon = 111320 * Math.cos(27.71 * Math.PI / 180);
  const lonScale = metresPerLon / (111320 * Math.cos(27.70455 * Math.PI / 180));
  const treesProjected = trees.map(({ x, z, r }) => [
    x * lonScale + (85.30735 - 85.316) * metresPerLon,
    z + (27.71 - 27.70455) * 111320,
    r,
  ]);
  await writeFile(resolve(output, 'ratna-trees.json'), JSON.stringify(treesProjected));
  if (!process.env.CAPTURE_COLLIDERS_ONLY) {
    for (const landmark of ['ratna', 'tundikhel', 'dharahara', 'rani', 'ghantaghar']) {
      const result = await capture(page, landmark, terrain);
      const path = resolve(output, `${landmark}.glb`);
      await writeFile(path, Buffer.from(result.glb, 'base64'));
      await writeFile(resolve(output, `web-${landmark}.png`), Buffer.from(result.preview, 'base64'));
      console.log(`${landmark}: ${result.meshes} source meshes, ${result.triangles} triangles → ${path}`);
    }
  }
} finally {
  await browser.close();
}

async function capture(page, landmark, terrain) {
  return page.evaluate(async ({ landmark, terrain }) => {
    const THREE = await import('three');
    const { GLTFExporter } = await import('/__capture/GLTFExporter.js');
    const { mergeVertices } = await import('/vendor/BufferGeometryUtils.js');
    const scene = window.__landmarkScene;
    const captures = window.__landmarkObjects;
    const out = new THREE.Scene();
    const boxes = new THREE.Box3();
    const middle = new THREE.Vector3();
    const matrix = new THREE.Matrix4();
    const roots = [...(captures[landmark] || [])];
    scene.updateMatrixWorld(true);
    for (const object of captures.district) {
      object.updateWorldMatrix(true, true);
      boxes.setFromObject(object).getCenter(middle);
      if (landmark === 'tundikhel' && (/^Tundikhel/.test(object.name) ||
          (middle.x >= 605 && middle.x <= 925 && middle.z >= -30 && middle.z <= 580 && boxes.max.y < 3))) {
        roots.push(object);
      }
      if (landmark === 'dharahara' && (object.name === 'Dharahara' ||
          (middle.x >= 415 && middle.x <= 590 && middle.z >= 355 && middle.z <= 495 &&
           boxes.max.x - boxes.min.x <= 180 && boxes.max.z - boxes.min.z <= 150))) {
        roots.push(object);
      }
    }

    const scale = Math.cos(27.71 * Math.PI / 180) / Math.cos(27.70455 * Math.PI / 180);
    const offsetX = (85.30735 - 85.316) * 111320 * Math.cos(27.71 * Math.PI / 180);
    const offsetZ = (27.71 - 27.70455) * 111320;
    const height = (x, z) => {
      const fx = THREE.MathUtils.clamp((x - terrain.minx) / (terrain.maxx - terrain.minx), 0, 1) * (terrain.nx - 1);
      const fz = THREE.MathUtils.clamp((z - terrain.minz) / (terrain.maxz - terrain.minz), 0, 1) * (terrain.nz - 1);
      const j = Math.min(Math.floor(fx), terrain.nx - 2), i = Math.min(Math.floor(fz), terrain.nz - 2);
      const u = fx - j, v = fz - i, row = i * terrain.nx + j;
      const a = terrain.h[row], b = terrain.h[row + 1];
      const d = terrain.h[row + terrain.nx], c = terrain.h[row + terrain.nx + 1];
      return v <= u ? a + (b - a) * u + (c - b) * v : a + (c - d) * u + (d - a) * v;
    };

    const buckets = new Map();
    const geometries = new Map();
    const materials = new Map();
    const scratchColor = new THREE.Color();
    const unseen = new Set();
    let meshes = 0;
    let triangles = 0;
    function push(geometry, material, world, instanceColor, fixedBase) {
      if (!geometries.has(geometry)) {
        const plain = geometry.index ? geometry.toNonIndexed() : geometry;
        geometries.set(geometry, plain);
      }
      const plain = geometries.get(geometry);
      const pos = plain.attributes.position;
      const norm = plain.attributes.normal;
      const uv = plain.attributes.uv;
      const colors = plain.attributes.color;
      const groups = Array.isArray(material)
        ? plain.groups : [{ start: 0, count: pos.count, materialIndex: 0 }];
      const normalMatrix = new THREE.Matrix3().getNormalMatrix(world);
      const bounds = new THREE.Box3().setFromBufferAttribute(pos).applyMatrix4(world);
      const extent = bounds.getSize(new THREE.Vector3());
      const center = bounds.getCenter(new THREE.Vector3());
      const follow = fixedBase === null && Math.max(extent.x, extent.z) > 9 && extent.y < 4;
      const base = fixedBase ?? height(center.x * scale + offsetX, center.z + offsetZ);
      const transform = (index) => {
        const point = new THREE.Vector3().fromBufferAttribute(pos, index).applyMatrix4(world);
        const normal = norm ? new THREE.Vector3().fromBufferAttribute(norm, index).applyNormalMatrix(normalMatrix) : new THREE.Vector3(0, 1, 0);
        const tex = uv ? new THREE.Vector2().fromBufferAttribute(uv, index) : new THREE.Vector2();
        const color = colors ? new THREE.Color().fromBufferAttribute(colors, index) : new THREE.Color(1, 1, 1);
        if (instanceColor) color.multiply(instanceColor);
        return [point, normal, tex, color];
      };
      const mirrored = world.determinant() < 0;
      for (const group of groups) {
        const mat = Array.isArray(material) ? material[group.materialIndex] : material;
        if (!mat || mat.visible === false) continue;
        if (!materials.has(mat)) {
          const copy = mat.isShaderMaterial ?
            new THREE.MeshStandardMaterial({ color: '#59817a', roughness: 0.43, side: THREE.DoubleSide }) : mat.clone();
          copy.vertexColors = true;
          for (const key of ['map', 'emissiveMap', 'roughnessMap', 'metalnessMap', 'aoMap']) {
            if (copy[key] && !copy.transparent && copy.alphaTest === 0) copy[key].userData.mimeType = 'image/jpeg';
          }
          materials.set(mat, copy);
        }
        const exported = materials.get(mat);
        const bucket = buckets.get(exported) ?? { position: [], normal: [], uv: [], color: [] };
        buckets.set(exported, bucket);
        const emit = (vertex) => {
          const [p, n, tex, color] = vertex;
          const x = p.x * scale + offsetX, z = p.z + offsetZ;
          bucket.position.push(x, p.y + (follow ? height(x, z) : base) + 0.15, z);
          bucket.normal.push(n.x, n.y, n.z);
          bucket.uv.push(tex.x, tex.y);
          bucket.color.push(color.r, color.g, color.b);
        };
        for (let i = group.start; i + 2 < Math.min(pos.count, group.start + group.count); i += 3) {
          const a = transform(i), b = transform(i + (mirrored ? 2 : 1)), c = transform(i + (mirrored ? 1 : 2));
          const steps = follow ? Math.ceil(Math.max(a[0].distanceTo(b[0]), a[0].distanceTo(c[0]), b[0].distanceTo(c[0])) / 10) : 1;
          if (steps <= 1) {
            emit(a); emit(b); emit(c);
            triangles++;
            continue;
          }
          const sample = (j, k) => {
            const u = j / steps, v = k / steps;
            return a.map((value, channel) => value.clone().lerp(b[channel], u / (1 - v || 1)).lerp(c[channel], v));
          };
          for (let y = 0; y < steps; y++) for (let x = 0; x < steps - y; x++) {
            emit(sample(x, y)); emit(sample(x + 1, y)); emit(sample(x, y + 1));
            triangles++;
            if (x + y < steps - 1) {
              emit(sample(x + 1, y)); emit(sample(x + 1, y + 1)); emit(sample(x, y + 1));
              triangles++;
            }
          }
        }
      }
    }
    for (const root of roots) {
      root.updateWorldMatrix(true, true);
      boxes.setFromObject(root).getCenter(middle);
      // Keep the tower and its components on the same vertical anchor.
      const fixedBase = root.name === 'Dharahara' ? height(middle.x * scale + offsetX, middle.z + offsetZ) : null;
      root.traverse((object) => {
        if (unseen.has(object) || !object.isMesh || object.isSkinnedMesh || !object.geometry.attributes.position) return;
        if (/shadow|collision|pedestrian|crowd|player/i.test(object.name)) return;
        unseen.add(object);
        meshes++;
        if (object.isInstancedMesh) {
          for (let i = 0; i < object.count; i++) {
            object.getMatrixAt(i, matrix);
            matrix.premultiply(object.matrixWorld);
            const color = object.instanceColor ? object.getColorAt(i, scratchColor) ?? scratchColor : null;
            push(object.geometry, object.material, matrix, color, fixedBase);
          }
        } else push(object.geometry, object.material, object.matrixWorld, null, fixedBase);
      });
    }
    for (const [material, attributes] of buckets) {
      if (!attributes.position.length) continue;
      const geometry = new THREE.BufferGeometry();
      for (const [name, values] of Object.entries(attributes)) {
        geometry.setAttribute(name, new THREE.Float32BufferAttribute(values, name === 'uv' ? 2 : 3));
      }
      out.add(new THREE.Mesh(mergeVertices(geometry), material));
    }
    if (!out.children.length) throw new Error(`No source meshes found for ${landmark}`);
    const glb = await new GLTFExporter().parseAsync(out, { binary: true, maxTextureSize: 512 });
    const bytes = new Uint8Array(glb);
    let encoded = '';
    for (let i = 0; i < bytes.length; i += 0x8000) encoded += String.fromCharCode(...bytes.subarray(i, i + 0x8000));

    const views = {
      ratna: [[-101, 3, 431], [-78, 0, 389]],
      tundikhel: [[-108, 3, 683], [-107, 4, 620]],
      dharahara: [[-272, 4, 1065], [-377, 42, 1052]],
      rani: [[-130, 4, 284], [-66, 4, 244]],
      ghantaghar: [[51, 3, 259], [83, 16, 282]],
    };
    const renderer = window.__landmarkRenderer;
    const canvas = renderer.domElement;
    const camera = new THREE.PerspectiveCamera(48, canvas.width / canvas.height, 0.5, 4200);
    const place = ([x, y, z]) => new THREE.Vector3((x - offsetX) / scale, y, z - offsetZ);
    camera.position.copy(place(views[landmark][0]));
    camera.lookAt(place(views[landmark][1]));
    renderer.render(scene, camera);
    const preview = canvas.toDataURL('image/png').split(',')[1];
    return { meshes, triangles, glb: btoa(encoded), preview };
  }, { landmark, terrain });
}
