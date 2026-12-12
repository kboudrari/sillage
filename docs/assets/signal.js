// All values belong to the on-page illustration. No audio devices are accessed.
const canvas = document.querySelector(".wire-area");
const context = canvas.getContext("2d");
const menus = Array.from(document.querySelectorAll(".controls select"));
const statusLine = document.querySelector(".route-status");
const motion = window.matchMedia("(prefers-reduced-motion: reduce)");
const positions = menus.map(menu => Number(menu.value));
let timer = 0;

function paint() {
  const { width, height } = canvas.getBoundingClientRect();
  if (!context || !width || !height) return;
  const scale = window.devicePixelRatio || 1;
  canvas.width = Math.round(width * scale);
  canvas.height = Math.round(height * scale);
  context.setTransform(scale, 0, 0, scale, 0, 0);
  positions.forEach((output, index) => {
    const start = height * (index === 0 ? 0.25 : 0.75);
    const end = height * (0.25 + 0.5 * output);
    context.strokeStyle = index === 0 ? "#b8faca" : "#ffb39c";
    // A family of sampled curves forms each channel's static waveform.
    for (let strand = -8; strand <= 8; strand++) {
      context.globalAlpha = strand === 0 ? 0.95 : 0.48;
      context.lineWidth = strand === 0 ? 1.6 : 0.9;
      context.beginPath();
      for (let x = 0; x <= Math.ceil(width); x++) {
        const t = Math.min(1, x / width);
        const bend = t * t * (3 - 2 * t);
        const envelope = Math.pow(Math.sin(Math.PI * t), 1.45);
        const wave = Math.sin(t * Math.PI * (index ? 5.6 : 4.5) + strand * 0.16 + index);
        const y = start + (end - start) * bend + envelope * wave * (height * 0.20) * (0.58 + strand / 17);
        if (x === 0) context.moveTo(x, y); else context.lineTo(x, y);
      }
      context.stroke();
    }
  });
}

function changeRoute() {
  cancelAnimationFrame(timer);
  const from = positions.slice();
  const targets = menus.map(menu => Number(menu.value));
  const begin = performance.now();
  function advance(now) {
    const t = motion.matches ? 1 : Math.min(1, (now - begin) / 250);
    positions.forEach((_, i) => { positions[i] = from[i] + (targets[i] - from[i]) * t; });
    paint();
    if (t < 1) timer = requestAnimationFrame(advance);
  }
  timer = requestAnimationFrame(advance);
  statusLine.textContent = menus.map(menu => menu.labels[0].querySelector(".app-name").textContent
    + " — " + menu.selectedOptions[0].textContent).join(". ");
}

menus.forEach(menu => { menu.disabled = false; menu.addEventListener("change", changeRoute); });
new ResizeObserver(paint).observe(canvas);
paint();
