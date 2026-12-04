export const WORLD = Object.freeze({ width: 1200, height: 720 });

export const WALLS = Object.freeze([
  { x: 275, y: 82, w: 30, h: 205 },
  { x: 275, y: 395, w: 30, h: 245 },
  { x: 420, y: 285, w: 175, h: 28 },
  { x: 590, y: 95, w: 28, h: 185 },
  { x: 590, y: 420, w: 28, h: 230 },
  { x: 755, y: 175, w: 205, h: 28 },
  { x: 810, y: 440, w: 28, h: 205 },
  { x: 925, y: 515, w: 175, h: 28 },
  { x: 1020, y: 85, w: 28, h: 155 },
]);

const CRYSTAL_STARTS = [
  { x: 145, y: 145 },
  { x: 495, y: 575 },
  { x: 1080, y: 330 },
];

const ENEMY_STARTS = [
  { x: 395, y: 160, patrol: [{ x: 395, y: 160 }, { x: 500, y: 160 }] },
  { x: 690, y: 335, patrol: [{ x: 690, y: 335 }, { x: 740, y: 365 }, { x: 690, y: 395 }] },
  { x: 945, y: 305, patrol: [{ x: 945, y: 305 }, { x: 1080, y: 285 }, { x: 1085, y: 395 }] },
  { x: 465, y: 485, patrol: [{ x: 465, y: 485 }, { x: 530, y: 530 }] },
];

const TAU = Math.PI * 2;
const HISTORY_STEP = 1 / 30;

const distance = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const clamp = (value, min, max) => Math.max(min, Math.min(max, value));

export function createGame() {
  const game = {
    elapsed: 0,
    status: 'playing',
    player: { x: 95, y: 620, radius: 13, angle: -Math.PI / 4, hp: 3, invulnerable: 0, stun: 0, shootCooldown: 0 },
    enemies: ENEMY_STARTS.map((enemy, index) => ({
      id: index,
      x: enemy.x,
      y: enemy.y,
      radius: 13,
      angle: Math.PI,
      patrol: enemy.patrol.map((point) => ({ ...point })),
      patrolIndex: 1,
      state: 'patrol',
      target: null,
      timer: 0,
      stun: 0,
      hp: 2,
      flash: 0,
      revealed: 0,
    })),
    bullets: [],
    pulses: [],
    noises: [],
    crystals: CRYSTAL_STARTS.map((point) => ({ ...point, collected: false })),
    exit: { x: 1110, y: 112, radius: 28 },
    history: [],
    historyClock: 0,
    isRewinding: false,
    rewindClock: 0,
    rewindFrames: [],
    echo: null,
    echoClock: 0,
    quantum: false,
    quantumAnchor: { x: 0, y: 0 },
    quantumCooldown: 0,
    sonarCooldown: 0,
    footstepsClock: 0,
    alert: 0,
    message: '回收 3 枚回响碎片，找到出口。',
    messageTime: 4,
    lastShot: false,
    hits: 0,
    kills: 0,
    pulseCount: 0,
    seenEnemies: new Set(),
  };
  game.history.push(snapshot(game));
  return game;
}

function snapshot(game) {
  return {
    x: game.player.x,
    y: game.player.y,
    angle: game.player.angle,
    shot: game.lastShot,
  };
}

function circleHitsRect(x, y, radius, rect) {
  const nearestX = clamp(x, rect.x, rect.x + rect.w);
  const nearestY = clamp(y, rect.y, rect.y + rect.h);
  return (x - nearestX) ** 2 + (y - nearestY) ** 2 < radius ** 2;
}

function canOccupy(x, y, radius) {
  if (x < 43 + radius || x > WORLD.width - 43 - radius || y < 43 + radius || y > WORLD.height - 43 - radius) {
    return false;
  }
  return !WALLS.some((wall) => circleHitsRect(x, y, radius, wall));
}

export function moveCircle(actor, dx, dy) {
  const nextX = clamp(actor.x + dx, 43 + actor.radius, WORLD.width - 43 - actor.radius);
  const nextY = clamp(actor.y + dy, 43 + actor.radius, WORLD.height - 43 - actor.radius);
  if (canOccupy(nextX, actor.y, actor.radius)) actor.x = nextX;
  if (canOccupy(actor.x, nextY, actor.radius)) actor.y = nextY;
}

function lineIntersectsRect(x1, y1, x2, y2, rect) {
  const dx = x2 - x1;
  const dy = y2 - y1;
  let low = 0;
  let high = 1;
  for (const [origin, direction, min, max] of [
    [x1, dx, rect.x, rect.x + rect.w],
    [y1, dy, rect.y, rect.y + rect.h],
  ]) {
    if (Math.abs(direction) < 1e-8) {
      if (origin < min || origin > max) return false;
      continue;
    }
    let first = (min - origin) / direction;
    let second = (max - origin) / direction;
    if (first > second) [first, second] = [second, first];
    low = Math.max(low, first);
    high = Math.min(high, second);
    if (low > high) return false;
  }
  return high >= 0 && low <= 1;
}

export function hasLineOfSight(x1, y1, x2, y2) {
  return !WALLS.some((wall) => lineIntersectsRect(x1, y1, x2, y2, wall));
}

function setMessage(game, text, duration = 2.1) {
  game.message = text;
  game.messageTime = duration;
}

function addNoise(game, x, y, radius, kind) {
  game.noises.push({ x, y, radius, kind, life: kind === 'sonar' ? 1.4 : 0.7 });
}

function startPulse(game) {
  if (game.sonarCooldown > 0) return false;
  game.sonarCooldown = 2.4;
  game.pulses.push({ x: game.player.x, y: game.player.y, radius: 0, life: 0.68, maxRadius: 455, hit: new Set() });
  addNoise(game, game.player.x, game.player.y, 470, 'sonar');
  game.pulseCount += 1;
  for (const enemy of game.enemies) {
    const gap = distance(game.player, enemy);
    if (gap <= 145 && hasLineOfSight(game.player.x, game.player.y, enemy.x, enemy.y)) {
      damageEnemy(game, enemy, 1, 'sonar');
      enemy.stun = Math.max(enemy.stun, 0.9);
    }
  }
  setMessage(game, '声波已发射：近距离可震退敌人。');
  return true;
}

function damageEnemy(game, enemy, amount, source) {
  if (enemy.hp <= 0) return;
  enemy.hp -= amount;
  enemy.flash = 0.16;
  if (enemy.hp <= 0) {
    enemy.state = 'down';
    enemy.stun = 99;
    game.kills += 1;
    if (source === 'echo') setMessage(game, '回响击中了目标。');
  } else {
    enemy.state = 'investigate';
    enemy.timer = 1.4;
    enemy.target = { x: game.player.x, y: game.player.y };
  }
}

function firePlayerShot(game, aimX, aimY) {
  const player = game.player;
  if (player.shootCooldown > 0 || game.status !== 'playing') return false;
  const angle = Math.atan2(aimY - player.y, aimX - player.x);
  player.angle = angle;
  player.shootCooldown = 0.24;
  game.lastShot = true;
  game.bullets.push({
    x: player.x + Math.cos(angle) * 19,
    y: player.y + Math.sin(angle) * 19,
    vx: Math.cos(angle) * 650,
    vy: Math.sin(angle) * 650,
    life: 0.68,
  });
  addNoise(game, player.x, player.y, 355, 'shot');
  return true;
}

function fireEchoShot(game, frame) {
  for (const enemy of game.enemies) {
    if (enemy.hp <= 0) continue;
    const dx = enemy.x - frame.x;
    const dy = enemy.y - frame.y;
    const along = dx * Math.cos(frame.angle) + dy * Math.sin(frame.angle);
    const across = Math.abs(dx * Math.sin(frame.angle) - dy * Math.cos(frame.angle));
    if (along > 0 && along < 440 && across < 23 && hasLineOfSight(frame.x, frame.y, enemy.x, enemy.y)) {
      damageEnemy(game, enemy, 1, 'echo');
      game.hits += 1;
      break;
    }
  }
}

function moveEcho(game, dt) {
  if (!game.echo) return;
  const echo = game.echo;
  echo.clock += dt;
  while (echo.index < echo.frames.length - 1 && echo.clock >= HISTORY_STEP) {
    echo.clock -= HISTORY_STEP;
    echo.index += 1;
    const frame = echo.frames[echo.index];
    echo.x = frame.x;
    echo.y = frame.y;
    echo.angle = frame.angle;
    if (frame.shot) fireEchoShot(game, frame);
  }
  if (echo.index >= echo.frames.length - 1 && echo.clock > 0.12) game.echo = null;
}

function updateBullets(game, dt) {
  for (let index = game.bullets.length - 1; index >= 0; index -= 1) {
    const bullet = game.bullets[index];
    bullet.x += bullet.vx * dt;
    bullet.y += bullet.vy * dt;
    bullet.life -= dt;
    const hitsWall = WALLS.some((wall) => circleHitsRect(bullet.x, bullet.y, 2, wall));
    const enemy = game.enemies.find((candidate) => candidate.hp > 0 && distance(bullet, candidate) < candidate.radius + 3);
    if (enemy) {
      damageEnemy(game, enemy, 1, 'bullet');
      game.hits += 1;
      game.bullets.splice(index, 1);
    } else if (bullet.life <= 0 || hitsWall) {
      game.bullets.splice(index, 1);
    }
  }
}

function canSee(enemy, target, range, viewAngle = Math.PI * 0.72) {
  const dx = target.x - enemy.x;
  const dy = target.y - enemy.y;
  const gap = Math.hypot(dx, dy);
  if (gap > range || !hasLineOfSight(enemy.x, enemy.y, target.x, target.y)) return false;
  if (gap < 58) return true;
  const angle = Math.atan2(dy, dx);
  let delta = (angle - enemy.angle + Math.PI * 3) % TAU - Math.PI;
  return Math.abs(delta) < viewAngle / 2;
}

function updateEnemies(game, dt) {
  for (const enemy of game.enemies) {
    if (enemy.hp <= 0) continue;
    enemy.flash = Math.max(0, enemy.flash - dt);
    enemy.stun = Math.max(0, enemy.stun - dt);
    enemy.revealed = Math.max(0, enemy.revealed - dt);
    if (enemy.stun > 0) continue;

    const playerVisible = canSee(enemy, game.player, 325);
    const anchorVisible = game.quantum && canSee(enemy, game.quantumAnchor, 325);
    if (game.quantum && (playerVisible || anchorVisible)) {
      game.quantum = false;
      game.quantumCooldown = 1.6;
      enemy.state = 'investigate';
      enemy.target = playerVisible ? { x: game.player.x, y: game.player.y } : { ...game.quantumAnchor };
      enemy.timer = 2;
      setMessage(game, '被观察到了：量子态坍缩！');
    }

    if (playerVisible) {
      enemy.state = 'hunt';
      enemy.target = { x: game.player.x, y: game.player.y };
      enemy.timer = 2.2;
      game.seenEnemies.add(enemy.id);
      game.alert = Math.min(1, game.alert + dt * 0.65);
    } else if (enemy.state !== 'hunt') {
      const noise = game.noises
        .filter((sound) => sound.life > 0 && distance(enemy, sound) < sound.radius && hasLineOfSight(enemy.x, enemy.y, sound.x, sound.y))
        .sort((a, b) => distance(enemy, a) - distance(enemy, b))[0];
      if (noise) {
        enemy.state = 'investigate';
        enemy.target = { x: noise.x, y: noise.y };
        enemy.timer = Math.max(enemy.timer, noise.kind === 'sonar' ? 2.3 : 1.5);
      }
    }

    if (enemy.state === 'hunt') {
      enemy.timer -= dt;
      if (!playerVisible && enemy.timer <= 0) {
        enemy.state = 'search';
        enemy.timer = 1.5;
      }
    } else if (enemy.state === 'investigate') {
      enemy.timer -= dt;
      if (enemy.timer <= 0 || (enemy.target && distance(enemy, enemy.target) < 20)) {
        enemy.state = 'patrol';
        enemy.target = null;
      }
    } else if (enemy.state === 'search') {
      enemy.timer -= dt;
      if (enemy.timer <= 0) {
        enemy.state = 'patrol';
        enemy.target = null;
      }
    }

    let target;
    let speed = 49;
    if (enemy.state === 'hunt') {
      target = enemy.target || game.player;
      speed = 103;
    } else if (enemy.state === 'investigate' || enemy.state === 'search') {
      target = enemy.target;
      speed = 69;
    } else {
      target = enemy.patrol[enemy.patrolIndex];
      if (distance(enemy, target) < 12) enemy.patrolIndex = (enemy.patrolIndex + 1) % enemy.patrol.length;
      target = enemy.patrol[enemy.patrolIndex];
    }
    if (!target) continue;
    const dx = target.x - enemy.x;
    const dy = target.y - enemy.y;
    const gap = Math.hypot(dx, dy);
    if (gap > 4) {
      enemy.angle = Math.atan2(dy, dx);
      moveCircle(enemy, Math.cos(enemy.angle) * speed * dt, Math.sin(enemy.angle) * speed * dt);
    }
    if (enemy.state === 'hunt' && distance(enemy, game.player) < 23 && game.player.invulnerable <= 0) {
      game.player.hp -= 1;
      game.player.invulnerable = 1.15;
      game.player.stun = 0.18;
      const pushAngle = Math.atan2(game.player.y - enemy.y, game.player.x - enemy.x);
      moveCircle(game.player, Math.cos(pushAngle) * 35, Math.sin(pushAngle) * 35);
      setMessage(game, game.player.hp > 0 ? '信号受损！保持移动。' : '信号已中断。');
      if (game.player.hp <= 0) game.status = 'lost';
    }
  }
  game.alert = Math.max(0, game.alert - dt * (game.enemies.some((enemy) => enemy.state === 'hunt' && enemy.hp > 0) ? 0.025 : 0.09));
}

function updateQuantum(game, input) {
  if (input.toggleQuantum && game.quantumCooldown <= 0) {
    game.quantum = !game.quantum;
    if (game.quantum) setMessage(game, '量子叠加已建立：分身会随准星移动。');
    else setMessage(game, '量子叠加已解除。');
  }
  if (!game.quantum) return;
  const dx = input.aimX - game.player.x;
  const dy = input.aimY - game.player.y;
  const gap = Math.hypot(dx, dy) || 1;
  const anchor = {
    x: game.player.x - (dx / gap) * 176,
    y: game.player.y - (dy / gap) * 176,
  };
  if (canOccupy(anchor.x, anchor.y, 12)) game.quantumAnchor = anchor;
}

function updateRewind(game, input, dt) {
  if (input.rewind) {
    game.isRewinding = true;
    game.rewindClock += dt;
    while (game.rewindClock >= HISTORY_STEP && game.history.length > 1) {
      game.rewindClock -= HISTORY_STEP;
      game.rewindFrames.push(game.history.pop());
      const previous = game.history[game.history.length - 1];
      game.player.x = previous.x;
      game.player.y = previous.y;
      game.player.angle = previous.angle;
    }
    return true;
  }
  if (!game.isRewinding) return false;
  game.isRewinding = false;
  game.rewindClock = 0;
  if (game.rewindFrames.length > 3) {
    const frames = game.rewindFrames.reverse();
    game.rewindFrames = [];
    game.echo = { frames, index: 0, clock: 0, x: frames[0].x, y: frames[0].y, angle: frames[0].angle };
    setMessage(game, `回响已生成：重演 ${(frames.length / 30).toFixed(1)} 秒。`);
  } else {
    game.rewindFrames.length = 0;
    setMessage(game, '可回溯的时间不足。');
  }
  game.historyClock = 0;
  return false;
}

function updateCrystalsAndExit(game) {
  for (const crystal of game.crystals) {
    if (!crystal.collected && distance(game.player, crystal) < 24) {
      crystal.collected = true;
      setMessage(game, '回响碎片已回收。');
    }
  }
  if (game.crystals.every((crystal) => crystal.collected) && distance(game.player, game.exit) < game.exit.radius + 10) {
    game.status = 'won';
    setMessage(game, '你带着自己的回声，离开了虚空。', 99);
  }
}

export function updateGame(game, input, rawDt) {
  const dt = clamp(rawDt, 0, 0.05);
  if (game.status !== 'playing') return;
  game.elapsed += dt;
  game.lastShot = false;
  game.player.shootCooldown = Math.max(0, game.player.shootCooldown - dt);
  game.player.invulnerable = Math.max(0, game.player.invulnerable - dt);
  game.player.stun = Math.max(0, game.player.stun - dt);
  game.sonarCooldown = Math.max(0, game.sonarCooldown - dt);
  game.quantumCooldown = Math.max(0, game.quantumCooldown - dt);
  game.messageTime = Math.max(0, game.messageTime - dt);
  for (const noise of game.noises) noise.life -= dt;
  game.noises = game.noises.filter((noise) => noise.life > 0);

  if (updateRewind(game, input, dt)) {
    updateEnemies(game, dt);
    moveEcho(game, dt);
    updateBullets(game, dt);
    updatePulses(game, dt);
    return;
  }

  if (game.player.stun <= 0) {
    const length = Math.hypot(input.moveX, input.moveY) || 1;
    const moving = input.moveX !== 0 || input.moveY !== 0;
    if (moving) {
      const speed = 225;
      moveCircle(game.player, (input.moveX / length) * speed * dt, (input.moveY / length) * speed * dt);
      game.footstepsClock -= dt;
      if (game.footstepsClock <= 0) {
        addNoise(game, game.player.x, game.player.y, 126, 'step');
        game.footstepsClock = 0.48;
      }
    } else {
      game.footstepsClock = 0;
    }
    game.player.angle = Math.atan2(input.aimY - game.player.y, input.aimX - game.player.x);
    if (input.shoot) firePlayerShot(game, input.aimX, input.aimY);
  }

  updateQuantum(game, input);
  if (input.sonar) startPulse(game);
  updateEnemies(game, dt);
  updateBullets(game, dt);
  updatePulses(game, dt);
  moveEcho(game, dt);
  updateCrystalsAndExit(game);

  game.historyClock += dt;
  while (game.historyClock >= HISTORY_STEP) {
    game.historyClock -= HISTORY_STEP;
    game.history.push(snapshot(game));
    if (game.history.length > 151) game.history.shift();
  }
}

function updatePulses(game, dt) {
  for (let index = game.pulses.length - 1; index >= 0; index -= 1) {
    const pulse = game.pulses[index];
    pulse.life -= dt;
    pulse.radius = pulse.maxRadius * (1 - pulse.life / 0.68);
    for (const enemy of game.enemies) {
      if (enemy.hp <= 0 || pulse.hit.has(enemy.id)) continue;
      if (distance(pulse, enemy) <= pulse.radius && distance(pulse, enemy) >= pulse.previousRadius - 16) {
        pulse.hit.add(enemy.id);
        enemy.revealed = Math.max(enemy.revealed, 1.8);
      }
    }
    pulse.previousRadius = pulse.radius;
    if (pulse.life <= 0) game.pulses.splice(index, 1);
  }
}
