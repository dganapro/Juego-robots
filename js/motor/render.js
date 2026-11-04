/**
 * Renderizador WebGL, cámara, posprocesado (bloom + película) y entorno PMREM.
 * Script clásico: comparte el ámbito global con los demás archivos de js/ (ver README).
 */
// ---------- motor ----------
let renderer;
try {
  renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
} catch (e) {
  document.getElementById('card').innerHTML =
    '<h1>Sin 3D</h1><p>Tu navegador no tiene WebGL activado, que es lo que necesita el juego.</p>';
  throw new Error('Sin WebGL');
}
const PR = Math.min(devicePixelRatio, TOUCH ? 1.5 : 2);
renderer.setPixelRatio(PR);
renderer.shadowMap.enabled = !TOUCH;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
const canvas = renderer.domElement;
canvas.className = 'gl';
stage.prepend(canvas);
const scene = new THREE.Scene();
scene.fog = new THREE.FogExp2(0x1c2540, 0.0026);
const camera = new THREE.PerspectiveCamera(68, 1, 0.1, 4500);
camera.rotation.order = 'YXZ';
let composer = null,
  film = null,
  bloomPass = null;
try {
  if (THREE.EffectComposer && THREE.UnrealBloomPass && THREE.RenderPass && THREE.ShaderPass) {
    composer = new THREE.EffectComposer(renderer);
    composer.setPixelRatio(TOUCH ? 1 : PR);
    composer.addPass(new THREE.RenderPass(scene, camera));
    bloomPass = new THREE.UnrealBloomPass(new THREE.Vector2(512, 512), 0.8, 0.5, 0.62);
    composer.addPass(bloomPass);
    // visor: curva fílmica, gradación, aberración, viñeta, líneas de escaneo, estática y alerta crítica
    film = new THREE.ShaderPass({
      uniforms: {
        tDiffuse: { value: null },
        time: { value: 0 },
        res: { value: new THREE.Vector2(1, 1) },
        hit: { value: 0 },
        crit: { value: 0 },
        glitch: { value: 0 },
      },
      vertexShader:
        'varying vec2 vUv;void main(){vUv=uv;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
      fragmentShader: `uniform sampler2D tDiffuse;uniform float time,hit,crit,glitch;uniform vec2 res;varying vec2 vUv;
      vec3 aces(vec3 x){return clamp((x*(2.51*x+.03))/(x*(2.43*x+.59)+.14),0.,1.);}
      float h1(float n){return fract(sin(n)*43758.5453);}
      void main(){vec2 uv=vUv;
        if(glitch>.01){float band=floor(uv.y*30.);float k=step(.62,h1(band+floor(time*30.)));uv.x+=(h1(band*7.13+floor(time*30.))-.5)*.07*glitch*k;}
        vec2 d=uv-.5;float r2=dot(d,d);float ca=(.004+hit*.02+crit*.006+glitch*.025)*r2*3.;
        vec3 c=vec3(texture2D(tDiffuse,uv+d*ca).r,texture2D(tDiffuse,uv).g,texture2D(tDiffuse,uv-d*ca).b);
        c=aces(c*1.35);
        float l=dot(c,vec3(.299,.587,.114));
        c=mix(c,c*vec3(.9,1.,1.1),(1.-l)*.35);c=mix(c,c*vec3(1.08,1.,.9),l*.35);
        c=mix(vec3(l),c,1.08);
        c*=1.-r2*1.1;
        c=mix(c,c*vec3(1.3,.5,.5),crit*smoothstep(.1,.45,r2)*(.55+.45*sin(time*12.566)));
        c*=.975+.025*sin(vUv.y*res.y*1.6);
        float n=fract(sin(dot(vUv*res+fract(time)*91.7,vec2(12.9898,78.233)))*43758.5453);
        c+=(n-.5)*(.04+glitch*.12);
        gl_FragColor=vec4(c,1.);}`,
    });
    composer.addPass(film);
  }
} catch (e) {
  composer = null;
}
function resize() {
  const w = stage.clientWidth,
    h = stage.clientHeight;
  renderer.setSize(w, h, false);
  if (composer) composer.setSize(w, h);
  if (film) film.uniforms.res.value.set(w, h);
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
}
addEventListener('resize', resize);
resize();
