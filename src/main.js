import { WORLD, WALLS, createGame, updateGame } from './simulation.js';

const canvas = document.querySelector('#game');
const ctx = canvas.getContext('2d');
const overlay = document.querySelector('#overlay');
const pauseCard = document.querySelector('#pause-card');
const healthEl = document.querySelector('#health');
const objectiveEl = document.querySelector('#objective');
const alertEl = document.querySelector('#alert');
const statusEl = document.querySelector('#status-message');
const audioButton = document.querySelector('#audio-button');
const rewindAbility = document.querySelector('#ability-rewind');
const sonarAbility = document.querySelector('#ability-sonar');
const quantumAbility = document.querySelector('#ability-quantum');

const keys = new Set();
const pointer = { x: 600, y: 360, down: false };
let game = createGame();
let active = false;
let paused = false;
let muted = false;
let lastTime = 0;
let audioContext = null;
let lastAlertSound = 0;
let wonOverlayShown = false;
let quantumPressed = false;

function getAudio() {
  if (muted) return null;
  if (!audioContext) {
    const AudioContext = window.AudioContext || window.webkitAudioContext;
    if (AudioContext) audioContext = new AudioContext();
  }
  if (audioContext?.state === 'suspended') audioContext.resume();
  return audioContext;
}

function tone(frequency, duration, type = 'sine', volume = 0.04, endFrequency = frequency) {
  const audio = getAudio();
  if (!audio) return;
  const oscillator = audio.createOscillator();
  const gain = audio.createGain();
  oscillator.type = type;
  oscillator.frequency.setValueAtTime(frequency, audio.currentTime);
  oscillator.frequency.exponentialRampToValueAtTime(Math.max(20, endFrequency), audio.currentTime + duration);
  gain.gain.setValueAtTime(volume, audio.currentTime);
  gain.gain.exponentialRampToValueAtTime(0.001, audio.currentTime + duration);
  oscillator.connect(gain);
  gain.connect(audio.destination);
  oscillator.start();
  oscillator.stop(audio.currentTime + duration);
}

function pointerPosition(event) {
  const bounds = canvas.getBoundingClientRect();
  pointer.x = ((event.clientX - bounds.left) / bounds.width) * WORLD.width;
  pointer.y = ((event.clientY - bounds.top) / bounds.height) * WORLD.height;
}

function inputFrame() {
  return {
    moveX: (keys.has('d') || keys.has('arrowright') ? 1 : 0) - (keys.has('a') || keys.has('arrowleft') ? 1 : 0),
    moveY: (keys.has('s') || keys.has('arrowdown') ? 1 : 0) - (keys.has('w') || keys.has('arrowup') ? 1 : 0),
    aimX: pointer.x,
    aimY: pointer.y,
    shoot: pointer.down,
    rewind: keys.has('r'),
    sonar: keys.has('e'),
    toggleQuantum: quantumPressed,
  };
}

function roundRect(x, y, width, height, radius) {
  ctx.beginPath();
  ctx.roundRect(x, y, width, height, radius);
}

function drawWorld() {
  const background = ctx.createLinearGradient(0, 0, WORLD.width, WORLD.height);
  background.addColorStop(0, '#0c121c');
  background.addColorStop(0.52, '#0a1018');
  background.addColorStop(1, '#10101b');
  ctx.fillStyle = background;
  ctx.fillRect(0, 0, WORLD.width, WORLD.height);

  ctx.save();
  ctx.strokeStyle = 'rgba(107, 145, 169, .075)';
  ctx.lineWidth = 1;
  for (let x = 44; x <= WORLD.width - 44; x += 40) {
    ctx.beginPath();
    ctx.moveTo(x, 44);
    ctx.lineTo(x, WORLD.height - 44);
    ctx.stroke();
  }
  for (let y = 44; y <= WORLD.height - 44; y += 40) {
    ctx.beginPath();
    ctx.moveTo(44, y);
    ctx.lineTo(WORLD.width - 44, y);
    ctx.stroke();
  }
  ctx.strokeStyle = 'rgba(125, 232, 224, .12)';
  ctx.setLineDash([3, 10]);
  ctx.strokeRect(43, 43, WORLD.width - 86, WORLD.height - 86);
  ctx.restore();

  for (const wall of WALLS) {
    ctx.save();
    ctx.shadowColor = 'rgba(0, 0, 0, .45)';
    ctx.shadowBlur = 16;
    ctx.shadowOffsetY = 7;
    roundRect(wall.x, wall.y, wall.w, wall.h, 5);
    ctx.fillStyle = '#182431';
    ctx.fill();
    ctx.shadowColor = 'transparent';
    ctx.strokeStyle = 'rgba(137, 176, 195, .24)';
    ctx.lineWidth = 1;
    ctx.stroke();
    ctx.fillStyle = 'rgba(127, 218, 210, .16)';
    if (wall.w < wall.h) ctx.fillRect(wall.x + 5, wall.y + 13, 2, wall.h - 26);
    else ctx.fillRect(wall.x + 13, wall.y + 5, wall.w - 26, 2);
    ctx.restore();
  }
}

function drawCrystal(crystal, index) {
  if (crystal.collected) return;
  const pulse = 1 + Math.sin(game.elapsed * 3.2 + index) * 0.08;
  ctx.save();
  ctx.translate(crystal.x, crystal.y);
  ctx.rotate(game.elapsed * 0.24 + index);
  ctx.scale(pulse, pulse);
  ctx.shadowColor = '#7de8e0';
  ctx.shadowBlur = 22;
  ctx.strokeStyle = '#a4fff4';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(0, -13);
  ctx.lineTo(10, -3);
  ctx.lineTo(7, 11);
  ctx.lineTo(-5, 11);
  ctx.lineTo(-10, -3);
  ctx.closePath();
  ctx.stroke();
  ctx.fillStyle = 'rgba(105, 227, 216, .15)';
  ctx.fill();
  ctx.restore();
  ctx.fillStyle = 'rgba(155, 237, 228, .65)';
  ctx.font = '9px "DM Mono", monospace';
  ctx.textAlign = 'center';
  ctx.fillText(`ECHO 0${index + 1}`, crystal.x, crystal.y + 28);
}

function drawExit() {
  const open = game.crystals.every((crystal) => crystal.collected);
  const exit = game.exit;
  ctx.save();
  ctx.translate(exit.x, exit.y);
  ctx.strokeStyle = open ? '#a895ff' : '#596579';
  ctx.shadowColor = open ? '#a895ff' : 'transparent';
  ctx.shadowBlur = open ? 24 : 0;
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.arc(0, 0, 22 + Math.sin(game.elapsed * 2) * 2, 0, Math.PI * 2);
  ctx.stroke();
  ctx.setLineDash([5, 5]);
  ctx.beginPath();
  ctx.arc(0, 0, 30, 0, Math.PI * 2);
  ctx.stroke();
  ctx.setLineDash([]);
  ctx.fillStyle = open ? 'rgba(168,149,255,.22)' : 'rgba(83,95,115,.14)';
  ctx.beginPath();
  ctx.arc(0, 0, 12, 0, Math.PI * 2);
  ctx.fill();
  ctx.restore();
  ctx.fillStyle = open ? '#c8bbff' : '#7b8799';
  ctx.font = '9px "DM Mono", monospace';
  ctx.textAlign = 'center';
  ctx.fillText(open ? 'EXIT · OPEN' : 'EXIT · SEALED', exit.x, exit.y + 47);
}

function drawNoise() {
  for (const noise of game.noises) {
    const alpha = Math.min(0.16, noise.life * 0.1);
    ctx.strokeStyle = noise.kind === 'sonar' ? `rgba(125,232,224,${alpha + .08})` : `rgba(168,149,255,${alpha})`;
    ctx.lineWidth = noise.kind === 'sonar' ? 1.5 : 1;
    ctx.setLineDash(noise.kind === 'sonar' ? [] : [4, 7]);
    ctx.beginPath();
    ctx.arc(noise.x, noise.y, noise.radius * (1 - noise.life / 1.4) * 0.25 + 15, 0, Math.PI * 2);
    ctx.stroke();
  }
  ctx.setLineDash([]);
}

function drawPulses() {
  for (const pulse of game.pulses) {
    const fade = Math.max(0, pulse.life / 0.68);
    ctx.beginPath();
    ctx.arc(pulse.x, pulse.y, pulse.radius, 0, Math.PI * 2);
    ctx.strokeStyle = `rgba(125,232,224,${fade * .76})`;
    ctx.lineWidth = 3 * fade + 0.7;
    ctx.shadowColor = '#7de8e0';
    ctx.shadowBlur = 14 * fade;
    ctx.stroke();
    ctx.shadowBlur = 0;
    ctx.beginPath();
    ctx.arc(pulse.x, pulse.y, pulse.radius * .92, 0, Math.PI * 2);
    ctx.strokeStyle = `rgba(168,149,255,${fade * .32})`;
    ctx.lineWidth = 1;
    ctx.stroke();
  }
}

function drawEnemy(enemy) {
  if (enemy.hp <= 0) {
    ctx.save();
    ctx.translate(enemy.x, enemy.y);
    ctx.rotate(game.elapsed * 0.2);
    ctx.strokeStyle = 'rgba(109, 123, 145, .5)';
    ctx.beginPath();
    ctx.arc(0, 0, 12, 0, Math.PI * 1.45);
    ctx.stroke();
    ctx.restore();
    return;
  }
  const aware = enemy.state === 'hunt' || enemy.state === 'investigate';
  ctx.save();
  ctx.translate(enemy.x, enemy.y);
  ctx.rotate(enemy.angle);
  ctx.fillStyle = aware ? 'rgba(255, 108, 126, .12)' : 'rgba(255, 108, 126, .07)';
  ctx.beginPath();
  ctx.moveTo(0, 0);
  ctx.arc(0, 0, aware ? 260 : 215, -0.5, 0.5);
  ctx.closePath();
  ctx.fill();
  ctx.restore();
  ctx.save();
  ctx.translate(enemy.x, enemy.y);
  ctx.rotate(enemy.angle);
  ctx.shadowColor = enemy.flash > 0 ? '#fff' : aware ? '#ff7286' : '#bb6f8b';
  ctx.shadowBlur = enemy.flash > 0 ? 20 : 10;
  ctx.fillStyle = enemy.flash > 0 ? '#fff5ee' : aware ? '#ee8396' : '#bc839b';
  ctx.beginPath();
  ctx.moveTo(15, 0);
  ctx.lineTo(-9, -9);
  ctx.lineTo(-6, 0);
  ctx.lineTo(-9, 9);
  ctx.closePath();
  ctx.fill();
  ctx.fillStyle = '#ffe4ea';
  ctx.fillRect(1, -2, 7, 4);
  ctx.restore();
  if (aware) {
    ctx.fillStyle = 'rgba(255, 144, 158, .88)';
    ctx.font = '9px "DM Mono", monospace';
    ctx.textAlign = 'center';
    ctx.fillText(enemy.state === 'hunt' ? '追踪中' : '调查中', enemy.x, enemy.y - 21);
  }
}

function drawQuantumAnchor() {
  if (!game.quantum) return;
  const anchor = game.quantumAnchor;
  ctx.save();
  ctx.globalAlpha = 0.78;
  ctx.translate(anchor.x, anchor.y);
  ctx.rotate(game.player.angle);
  ctx.strokeStyle = '#a895ff';
  ctx.shadowColor = '#a895ff';
  ctx.shadowBlur = 18;
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.arc(0, 0, 13, 0, Math.PI * 2);
  ctx.stroke();
  ctx.beginPath();
  ctx.moveTo(14, 0);
  ctx.lineTo(-7, -8);
  ctx.lineTo(-5, 0);
  ctx.lineTo(-7, 8);
  ctx.closePath();
  ctx.stroke();
  ctx.restore();
  ctx.setLineDash([3, 9]);
  ctx.strokeStyle = 'rgba(168,149,255,.28)';
  ctx.beginPath();
  ctx.moveTo(game.player.x, game.player.y);
  ctx.lineTo(anchor.x, anchor.y);
  ctx.stroke();
  ctx.setLineDash([]);
}

function drawEcho() {
  if (!game.echo) return;
  const echo = game.echo;
  ctx.save();
  ctx.globalAlpha = 0.38 + Math.sin(game.elapsed * 16) * 0.08;
  ctx.translate(echo.x, echo.y);
  ctx.rotate(echo.angle);
  ctx.shadowColor = '#7de8e0';
  ctx.shadowBlur = 18;
  ctx.strokeStyle = '#89fff0';
  ctx.fillStyle = 'rgba(115, 255, 234, .15)';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(16, 0);
  ctx.lineTo(-9, -10);
  ctx.lineTo(-6, 0);
  ctx.lineTo(-9, 10);
  ctx.closePath();
  ctx.fill();
  ctx.stroke();
  ctx.restore();
}

function drawPlayer() {
  const player = game.player;
  if (player.invulnerable > 0 && Math.floor(game.elapsed * 15) % 2 === 0) return;
  ctx.save();
  ctx.translate(player.x, player.y);
  ctx.rotate(player.angle);
  ctx.shadowColor = game.isRewinding ? '#a895ff' : '#7de8e0';
  ctx.shadowBlur = 19;
  ctx.fillStyle = game.isRewinding ? '#c4b8ff' : '#d8fff8';
  ctx.beginPath();
  ctx.moveTo(16, 0);
  ctx.lineTo(-10, -10);
  ctx.lineTo(-6, 0);
  ctx.lineTo(-10, 10);
  ctx.closePath();
  ctx.fill();
  ctx.shadowBlur = 0;
  ctx.fillStyle = '#24434c';
  ctx.beginPath();
  ctx.arc(0, 0, 4, 0, Math.PI * 2);
  ctx.fill();
  ctx.restore();
  ctx.strokeStyle = 'rgba(125,232,224,.18)';
  ctx.beginPath();
  ctx.arc(player.x, player.y, 20, game.elapsed * 0.4, game.elapsed * 0.4 + Math.PI * 1.25);
  ctx.stroke();
}

function drawBullets() {
  for (const bullet of game.bullets) {
    ctx.save();
    ctx.shadowColor = '#ffe2a1';
    ctx.shadowBlur = 12;
    ctx.fillStyle = '#ffe2a1';
    ctx.beginPath();
    ctx.arc(bullet.x, bullet.y, 3, 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
  }
}

function drawRewindTrail() {
  if (!game.isRewinding || game.rewindFrames.length < 2) return;
  ctx.beginPath();
  ctx.moveTo(game.player.x, game.player.y);
  for (let i = 0; i < game.rewindFrames.length; i += 3) {
    ctx.lineTo(game.rewindFrames[i].x, game.rewindFrames[i].y);
  }
  ctx.strokeStyle = 'rgba(168,149,255,.35)';
  ctx.lineWidth = 2;
  ctx.setLineDash([4, 7]);
  ctx.stroke();
  ctx.setLineDash([]);
}

function drawAtmosphere() {
  const darkness = ctx.createRadialGradient(game.player.x, game.player.y, 25, game.player.x, game.player.y, 475);
  darkness.addColorStop(0, 'rgba(2, 5, 10, 0)');
  darkness.addColorStop(.63, 'rgba(2, 5, 10, .14)');
  darkness.addColorStop(1, 'rgba(2, 5, 10, .73)');
  ctx.fillStyle = darkness;
  ctx.fillRect(0, 0, WORLD.width, WORLD.height);
  const vignette = ctx.createRadialGradient(WORLD.width / 2, WORLD.height / 2, 240, WORLD.width / 2, WORLD.height / 2, 760);
  vignette.addColorStop(0, 'rgba(0,0,0,0)');
  vignette.addColorStop(1, 'rgba(0,0,0,.48)');
  ctx.fillStyle = vignette;
  ctx.fillRect(0, 0, WORLD.width, WORLD.height);
}

function drawCrosshair() {
  if (!active || paused) return;
  ctx.save();
  ctx.translate(pointer.x, pointer.y);
  ctx.strokeStyle = 'rgba(204, 239, 239, .72)';
  ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.arc(0, 0, 7, 0, Math.PI * 2);
  ctx.moveTo(-12, 0); ctx.lineTo(-5, 0);
  ctx.moveTo(12, 0); ctx.lineTo(5, 0);
  ctx.moveTo(0, -12); ctx.lineTo(0, -5);
  ctx.moveTo(0, 12); ctx.lineTo(0, 5);
  ctx.stroke();
  ctx.restore();
}

function draw() {
  ctx.clearRect(0, 0, WORLD.width, WORLD.height);
  drawWorld();
  drawExit();
  game.crystals.forEach(drawCrystal);
  drawNoise();
  drawQuantumAnchor();
  game.enemies.forEach(drawEnemy);
  drawBullets();
  drawEcho();
  drawPlayer();
  drawPulses();
  drawRewindTrail();
  drawAtmosphere();
  drawCrosshair();
  if (game.isRewinding) {
    ctx.fillStyle = 'rgba(168,149,255,.85)';
    ctx.font = '11px "DM Mono", monospace';
    ctx.textAlign = 'center';
    ctx.fillText(`回溯中  ${(game.rewindFrames.length / 30).toFixed(1)}s`, WORLD.width / 2, 96);
  }
}

function updateHud() {
  healthEl.replaceChildren();
  for (let i = 0; i < 3; i += 1) {
    const pip = document.createElement('i');
    if (i >= game.player.hp) pip.className = 'empty';
    healthEl.append(pip);
  }
  const collected = game.crystals.filter((crystal) => crystal.collected).length;
  objectiveEl.innerHTML = `回收回响碎片 <span>${collected} / 3</span>`;
  alertEl.textContent = game.alert > 0.28 ? '猎手已警觉' : '未被发现';
  alertEl.classList.toggle('alerted', game.alert > 0.28);
  statusEl.textContent = game.messageTime > 0 ? game.message : '';
  rewindAbility.classList.toggle('active', game.isRewinding);
  rewindAbility.querySelector('i').textContent = game.isRewinding ? `${(game.rewindFrames.length / 30).toFixed(1)}s` : '就绪';
  sonarAbility.classList.toggle('cooldown', game.sonarCooldown > 0);
  sonarAbility.querySelector('i').textContent = game.sonarCooldown > 0 ? `${game.sonarCooldown.toFixed(1)}s` : '就绪';
  quantumAbility.classList.toggle('active', game.quantum);
  quantumAbility.classList.toggle('cooldown', game.quantumCooldown > 0);
  quantumAbility.querySelector('i').textContent = game.quantum ? '叠加中' : game.quantumCooldown > 0 ? `${game.quantumCooldown.toFixed(1)}s` : '就绪';
}

function finishGame() {
  active = false;
  overlay.classList.remove('hidden');
  const card = overlay.querySelector('.title-card');
  if (game.status === 'won') {
    card.querySelector('.eyebrow').textContent = '行动完成 / 信号已归档';
    card.querySelector('h1').innerHTML = '回声<span>已归</span>';
    card.querySelector('.subtitle').textContent = 'THE VOID REMEMBERS';
    card.querySelector('.story').innerHTML = `回收全部碎片并成功撤离。<br>击中 ${game.hits} 次 · 消灭 ${game.kills} 名猎手`;
    document.querySelector('#start-button').innerHTML = '再次进入 <span>→</span>';
  } else {
    card.querySelector('.eyebrow').textContent = '信号中断 / 任务失败';
    card.querySelector('h1').innerHTML = '虚空<span>吞没</span>';
    card.querySelector('.subtitle').textContent = 'THE ECHO FADES';
    card.querySelector('.story').innerHTML = '你被猎手锁定了。<br>倒带，改变过去，再试一次。';
    document.querySelector('#start-button').innerHTML = '重新开始 <span>→</span>';
  }
}

function frame(time) {
  const dt = lastTime ? Math.min((time - lastTime) / 1000, 0.05) : 0;
  lastTime = time;
  if (active && !paused) {
    updateGame(game, inputFrame(), dt);
    quantumPressed = false;
    if (game.pulseCount > (frame.lastPulseCount || 0)) {
      tone(630, .44, 'sine', .09, 82);
      tone(180, .25, 'triangle', .025, 360);
      frame.lastPulseCount = game.pulseCount;
    }
    if (game.lastShot) tone(185, .065, 'triangle', .023, 82);
    if (game.alert > .75 && time - lastAlertSound > 1000) {
      tone(410, .11, 'sine', .012, 360);
      lastAlertSound = time;
    }
    if (game.status !== 'playing' && !wonOverlayShown) {
      wonOverlayShown = true;
      finishGame();
    }
    updateHud();
  }
  draw();
  requestAnimationFrame(frame);
}

document.querySelector('#start-button').addEventListener('click', () => {
  game = createGame();
  wonOverlayShown = false;
  active = true;
  paused = false;
  overlay.classList.add('hidden');
  pauseCard.hidden = true;
  lastTime = performance.now();
  getAudio();
  tone(280, .25, 'sine', .04, 560);
});

canvas.addEventListener('pointermove', pointerPosition);
canvas.addEventListener('pointerdown', (event) => {
  if (event.button !== 0) return;
  pointer.down = true;
  pointerPosition(event);
  canvas.setPointerCapture(event.pointerId);
  if (active) getAudio();
});
canvas.addEventListener('pointerup', () => { pointer.down = false; });
canvas.addEventListener('pointercancel', () => { pointer.down = false; });
canvas.addEventListener('contextmenu', (event) => event.preventDefault());

window.addEventListener('keydown', (event) => {
  const key = event.key.toLowerCase();
  if ([' ', 'arrowup', 'arrowdown', 'arrowleft', 'arrowright'].includes(key)) event.preventDefault();
  if (key === 'escape' && active) {
    paused = !paused;
    pauseCard.hidden = !paused;
    return;
  }
  if (event.repeat && ['e', 'q'].includes(key)) return;
  keys.add(key);
  if (key === 'e' && active && !paused) {
    const before = game.pulseCount;
    updateGame(game, { ...inputFrame(), sonar: true }, 0);
    if (game.pulseCount > before) {
      tone(630, .44, 'sine', .09, 82);
      tone(180, .25, 'triangle', .025, 360);
    }
  }
  if (key === 'q' && active && !paused) quantumPressed = true;
  if (key === 'm') {
    muted = !muted;
    audioButton.innerHTML = `音效 <span>${muted ? '关' : '开'}</span>`;
  }
});

function setQuantumMessage() {
  game.message = '量子叠加已建立：分身会随准星移动。';
  game.messageTime = 2.1;
  tone(470, .18, 'sine', .03, 740);
}

window.addEventListener('keyup', (event) => {
  keys.delete(event.key.toLowerCase());
  if (event.key.toLowerCase() === 'e') {
    keys.delete('e');
  }
});

window.addEventListener('blur', () => {
  keys.clear();
  pointer.down = false;
  if (active && !paused) {
    paused = true;
    pauseCard.hidden = false;
  }
});

audioButton.addEventListener('click', () => {
  muted = !muted;
  audioButton.innerHTML = `音效 <span>${muted ? '关' : '开'}</span>`;
});

requestAnimationFrame(frame);
