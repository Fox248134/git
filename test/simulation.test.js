import test from 'node:test';
import assert from 'node:assert/strict';
import { createGame, hasLineOfSight, moveCircle, updateGame } from '../src/simulation.js';

test('player collision keeps the character outside walls', () => {
  const player = { x: 250, y: 160, radius: 13 };
  moveCircle(player, 50, 0);
  assert.ok(player.x < 275);
  assert.equal(player.y, 160);
});

test('a bulkhead blocks vision and sound propagation', () => {
  assert.equal(hasLineOfSight(230, 160, 340, 160), false);
  assert.equal(hasLineOfSight(230, 340, 340, 340), true);
});

test('holding rewind restores a past position and release creates a replay echo', () => {
  const game = createGame();
  game.player.y = 350;
  game.history[0].y = 350;
  const idle = { moveX: 0, moveY: 0, aimX: 500, aimY: 620, shoot: false, rewind: false };
  const moving = { ...idle, moveX: 1 };
  for (let i = 0; i < 45; i += 1) updateGame(game, moving, 1 / 30);
  const futureX = game.player.x;
  assert.ok(futureX > 300);
  for (let i = 0; i < 30; i += 1) updateGame(game, { ...idle, rewind: true }, 1 / 30);
  assert.ok(game.player.x < futureX - 100);
  updateGame(game, idle, 1 / 30);
  assert.ok(game.echo);
  assert.ok(game.echo.frames.length >= 30);
});

test('sonar emits an expanding pulse and makes nearby enemies investigate', () => {
  const game = createGame();
  game.player.x = 780;
  game.player.y = 335;
  const input = { moveX: 0, moveY: 0, aimX: 800, aimY: 340, shoot: false, rewind: false, sonar: true };
  updateGame(game, input, 1 / 30);
  assert.equal(game.pulseCount, 1);
  assert.equal(game.pulses.length, 1);
  assert.ok(game.noises.some((noise) => noise.kind === 'sonar'));
  assert.equal(game.enemies[1].state, 'investigate');
  for (let i = 0; i < 10; i += 1) updateGame(game, { ...input, sonar: false }, 1 / 30);
  assert.ok(game.enemies[1].revealed > 0);
});

test('quantum state collapses when a hunter observes either position', () => {
  const game = createGame();
  const enemy = game.enemies[0];
  enemy.x = 500;
  enemy.y = 160;
  enemy.angle = Math.PI;
  game.quantum = true;
  game.quantumAnchor = { x: 400, y: 160 };
  const input = { moveX: 0, moveY: 0, aimX: 500, aimY: 160, shoot: false, rewind: false };
  updateGame(game, input, 1 / 30);
  assert.equal(game.quantum, false);
  assert.ok(game.quantumCooldown > 0);
  assert.match(game.message, /坍缩/);
});
