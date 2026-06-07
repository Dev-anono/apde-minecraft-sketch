import processing.opengl.*;

// === ПАРАМЕТРЫ МИРА И ИГРОКА ===
float blockSize = 60;
int WORLD_W = 16;
int WORLD_H = 4;
int WORLD_D = 16;
int[][][] world = new int[WORLD_W][WORLD_H][WORLD_D];

// Игрок (Физика и хитбокс)
float playerSize = blockSize * 0.6;
float playerHeight = blockSize * 1.8;
float playerX = 0, playerY = 0, playerZ = 0;
float velocityX = 0, velocityY = 0, velocityZ = 0;
float gravity = 0.5;
float jumpStrength = -9;
boolean isGrounded = false;
float moveSpeed = 3.5;

// Направление взгляда игрока
float playerYaw = 0;
float playerPitch = 0;

// === СВОБОДНАЯ КАМЕРА РЕДАКТОРА (СПЕКТАТОР) ===
float freeCamX = 0, freeCamY = 0, freeCamZ = 0;
float freeCamYaw = 0;
float freeCamPitch = 0;
float lastTouchCX = -1, lastTouchCY = -1, lastPinchDist = -1;

// Состояния игры
boolean isControllingPlayer = true;
boolean isPaused = false;

// === ТРЕКИНГ МУЛЬТИТАЧА ===
int joyTouchId = -1;
int jumpTouchId = -1;
int lookTouchId = -1;
float lastLookX, lastLookY;

// === ИНТЕРФЕЙС И КНОПКИ (MATERIAL DESIGN 3) ===
boolean joystickActive = false;
float joyTouchX, joyTouchY, joyCurrentX, joyCurrentY;
float joySize, joySubSize;

float jumpBtnX, jumpBtnY, jumpBtnR;
float pauseBtnX, pauseBtnY, pauseBtnW, pauseBtnH;

int md3BgColor;

// === СИСТЕМА УМНОГО ЛОМАНИЯ И УСТАНОВКИ ===
boolean isMining = false;
boolean miningTriggered = false;
int mineStartTime = 0;
float mineStartPointX = 0, mineStartPointY = 0;

int lastTargetX = -1, lastTargetY = -1, lastTargetZ = -1;
int sideHit = -1;

PImage textureTop, textureBottom, textureSide;

// === VBO (ВЕРТЕКСНЫЙ БУФЕР) ===
PShape worldMesh;
boolean worldNeedsRebuild = true;

void setup() {
  fullScreen(P3D);
  orientation(LANDSCAPE);
  textureMode(NORMAL);

  ((PGraphicsOpenGL)g).textureSampling(2);

  joySize = min(width, height) * 0.32;
  joySubSize = joySize * 0.38;
  jumpBtnR = min(width, height) * 0.11;

  jumpBtnX = width - jumpBtnR - 80;
  jumpBtnY = height - jumpBtnR - 80;

  pauseBtnW = 75;
  pauseBtnH = 75;
  pauseBtnX = 40;
  pauseBtnY = 40;

  md3BgColor = color(28, 27, 31, 190);

  generateWorld();
  respawnPlayer();
  generateCleanTextures();
  rebuildWorldMesh();
}

void generateWorld() {
  for (int x = 0; x < WORLD_W; x++) {
    for (int z = 0; z < WORLD_D; z++) {
      for (int y = 0; y < WORLD_H; y++) {
        world[x][y][z] = 0;
      }
      world[x][0][z] = 1;
      if (random(1) > 0.82) world[x][1][z] = 1;
    }
  }
}

void respawnPlayer() {
  playerX = 0;
  playerZ = 0;
  playerY = -blockSize * 4;
  velocityX = 0;
  velocityY = 0;
  velocityZ = 0;
}

void draw() {
  background(135, 206, 235);
  hint(ENABLE_DEPTH_TEST);

  perspective(PI/3.0, (float)width/(float)height, 1.0, 2000.0);

  ambientLight(140, 140, 140);
  directionalLight(160, 160, 160, -0.5, 1, -0.5);

  if (!isPaused) {
    handleControls();
    updatePhysics();
    checkTargetBlock();
  }

  // Пересобрать меш, если мир изменился
  if (worldNeedsRebuild) {
    rebuildWorldMesh();
    worldNeedsRebuild = false;
  }

  pushMatrix();

  if (isControllingPlayer) {
    camera(playerX, playerY - playerHeight/4, playerZ,
      playerX - sin(playerYaw)*cos(playerPitch),
      playerY - playerHeight/4 + sin(playerPitch),
      playerZ - cos(playerYaw)*cos(playerPitch),
      0, 1, 0);
  } else {
    float lookX = -sin(freeCamYaw) * cos(freeCamPitch);
    float lookY = sin(freeCamPitch);
    float lookZ = -cos(freeCamYaw) * cos(freeCamPitch);

    camera(freeCamX, freeCamY, freeCamZ,
      freeCamX + lookX, freeCamY + lookY, freeCamZ + lookZ,
      0, 1, 0);
  }

  // Рисуем VBO-меш мира
  noStroke();
  shape(worldMesh);

  // Подсветка целевого блока (поверх меша)
  if (isControllingPlayer && lastTargetX != -1 && !isPaused) {
    float offsetX = (WORLD_W / 2.0) * blockSize;
    float offsetZ = (WORLD_D / 2.0) * blockSize;
    float wx = lastTargetX * blockSize - offsetX + blockSize/2;
    float wy = -lastTargetY * blockSize - blockSize/2;
    float wz = lastTargetZ * blockSize - offsetZ + blockSize/2;
    pushMatrix();
    translate(wx, wy, wz);
    noFill();
    stroke(255, 255, 255, 220);
    strokeWeight(3.5);
    box(blockSize * 1.01);
    popMatrix();
  }

  // Индикатор игрока в режиме редактора
  if (!isControllingPlayer) {
    pushMatrix();
    translate(playerX, playerY, playerZ);
    fill(231, 76, 60);
    noStroke();
    box(playerSize, playerHeight, playerSize);

    translate(0, -playerHeight/4, 0);
    rotateY(playerYaw);
    rotateX(playerPitch);
    stroke(46, 204, 113);
    strokeWeight(4);
    line(0, 0, 0, 0, 0, -blockSize * 3);
    popMatrix();
  }

  popMatrix();
  drawUI();
}

// === VBO: СБОРКА МЕША МИРА ===
void rebuildWorldMesh() {
  if (worldMesh != null) {
    try {
      worldMesh.delete();
    } catch (Exception e) {
      worldMesh = null;
    }
  }
  worldMesh = createShape(GROUP);

  float offsetX = (WORLD_W / 2.0) * blockSize;
  float offsetZ = (WORLD_D / 2.0) * blockSize;

  for (int x = 0; x < WORLD_W; x++) {
    for (int y = 0; y < WORLD_H; y++) {
      for (int z = 0; z < WORLD_D; z++) {
        if (world[x][y][z] == 1) {
          float wx = x * blockSize - offsetX;
          float wy = -y * blockSize - blockSize;
          float wz = z * blockSize - offsetZ;

          PShape cube = createShape();
          cube.beginShape(QUADS);
          cube.noStroke();

          float r = blockSize / 2.0;

          // Верх (textureTop)
          if (!hasBlock(x, y + 1, z)) {
            cube.texture(textureTop);
            cube.vertex(wx - r, wy - r, wz - r, 0, 0);
            cube.vertex(wx + r, wy - r, wz - r, 1, 0);
            cube.vertex(wx + r, wy - r, wz + r, 1, 1);
            cube.vertex(wx - r, wy - r, wz + r, 0, 1);
          }
          // Низ (textureBottom)
          if (!hasBlock(x, y - 1, z)) {
            cube.texture(textureBottom);
            cube.vertex(wx - r, wy + r, wz + r, 0, 0);
            cube.vertex(wx + r, wy + r, wz + r, 1, 0);
            cube.vertex(wx + r, wy + r, wz - r, 1, 1);
            cube.vertex(wx - r, wy + r, wz - r, 0, 1);
          }
          // Перед (Z+)
          if (!hasBlock(x, y, z + 1)) {
            cube.texture(textureSide);
            cube.vertex(wx - r, wy - r, wz + r, 0, 0);
            cube.vertex(wx + r, wy - r, wz + r, 1, 0);
            cube.vertex(wx + r, wy + r, wz + r, 1, 1);
            cube.vertex(wx - r, wy + r, wz + r, 0, 1);
          }
          // Зад (Z-)
          if (!hasBlock(x, y, z - 1)) {
            cube.texture(textureSide);
            cube.vertex(wx + r, wy - r, wz - r, 0, 0);
            cube.vertex(wx - r, wy - r, wz - r, 1, 0);
            cube.vertex(wx - r, wy + r, wz - r, 1, 1);
            cube.vertex(wx + r, wy + r, wz - r, 0, 1);
          }
          // Право (X+)
          if (!hasBlock(x + 1, y, z)) {
            cube.texture(textureSide);
            cube.vertex(wx + r, wy - r, wz + r, 1, 0);
            cube.vertex(wx + r, wy - r, wz - r, 0, 0);
            cube.vertex(wx + r, wy + r, wz - r, 0, 1);
            cube.vertex(wx + r, wy + r, wz + r, 1, 1);
          }
          // Лево (X-)
          if (!hasBlock(x - 1, y, z)) {
            cube.texture(textureSide);
            cube.vertex(wx - r, wy - r, wz - r, 1, 0);
            cube.vertex(wx - r, wy - r, wz + r, 0, 0);
            cube.vertex(wx - r, wy + r, wz + r, 0, 1);
            cube.vertex(wx - r, wy + r, wz - r, 1, 1);
          }

          cube.endShape();
          worldMesh.addChild(cube);
        }
      }
    }
  }
}

void updatePhysics() {
  velocityY += gravity;

  playerX += velocityX;
  handleBlockCollisions("X");

  playerZ += velocityZ;
  handleBlockCollisions("Z");

  playerY += velocityY;
  isGrounded = false;
  handleBlockCollisions("Y");

  velocityX *= 0.5;
  velocityZ *= 0.5;
}

void handleBlockCollisions(String axis) {
  float offsetX = (WORLD_W / 2.0) * blockSize;
  float offsetZ = (WORLD_D / 2.0) * blockSize;

  float pMinX = playerX - playerSize/2 + offsetX;
  float pMaxX = playerX + playerSize/2 + offsetX;
  float pMinY = -playerY - playerHeight/2;
  float pMaxY = -playerY + playerHeight/2;
  float pMinZ = playerZ - playerSize/2 + offsetZ;
  float pMaxZ = playerZ + playerSize/2 + offsetZ;

  int startX = max(0, floor(pMinX / blockSize));
  int endX = min(WORLD_W - 1, floor(pMaxX / blockSize));
  int startY = max(0, floor(pMinY / blockSize));
  int endY = min(WORLD_H - 1, floor(pMaxY / blockSize));
  int startZ = max(0, floor(pMinZ / blockSize));
  int endZ = min(WORLD_D - 1, floor(pMaxZ / blockSize));

  for (int x = startX; x <= endX; x++) {
    for (int y = startY; y <= endY; y++) {
      for (int z = startZ; z <= endZ; z++) {
        if (world[x][y][z] == 1) {
          float bMinX = x * blockSize;
          float bMaxX = (x + 1) * blockSize;
          float bMinY = y * blockSize;
          float bMaxY = (y + 1) * blockSize;
          float bMinZ = z * blockSize;
          float bMaxZ = (z + 1) * blockSize;

          if (pMaxX > bMinX && pMinX < bMaxX && pMaxY > bMinY && pMinY < bMaxY && pMaxZ > bMinZ && pMinZ < bMaxZ) {
            if (axis.equals("X")) {
              if (velocityX > 0) playerX = bMinX - playerSize/2 - offsetX;
              if (velocityX < 0) playerX = bMaxX + playerSize/2 - offsetX;
            }
            if (axis.equals("Z")) {
              if (velocityZ > 0) playerZ = bMinZ - playerSize/2 - offsetZ;
              if (velocityZ < 0) playerZ = bMaxZ + playerSize/2 - offsetZ;
            }
            if (axis.equals("Y")) {
              if (velocityY > 0) {
                playerY = -bMaxY - playerHeight/2;
                velocityY = 0;
                isGrounded = true;
              }
              if (velocityY < 0) {
                playerY = -bMinY + playerHeight/2;
                velocityY = 0;
              }
            }
          }
        }
      }
    }
  }
}

// === УПРАВЛЕНИЕ: РЕЖИМ ИГРОКА И СВОБОДНЫЙ 3D РЕДАКТОР ===
void handleControls() {
  velocityX = 0;
  velocityZ = 0;

  if (isControllingPlayer) {
    boolean foundJoyTouch = false;
    boolean foundJumpTouch = false;
    boolean foundLookTouch = false;

    for (int i = 0; i < touches.length; i++) {
      int id = touches[i].id;
      float tx = touches[i].x;
      float ty = touches[i].y;

      if (id == joyTouchId) {
        foundJoyTouch = true;
        joyCurrentX = tx;
        joyCurrentY = ty;
        float dx = joyCurrentX - joyTouchX;
        float dy = joyCurrentY - joyTouchY;
        float len = sqrt(dx*dx + dy*dy);
        if (len > joySize/2) {
          dx = (dx / len) * (joySize/2);
          dy = (dy / len) * (joySize/2);
        }

        float forwardX = -sin(playerYaw);
        float forwardZ = -cos(playerYaw);
        float rightX = cos(playerYaw);
        float rightZ = -sin(playerYaw);
        float factorY = dy / (joySize/2);
        float factorX = dx / (joySize/2);

        velocityX = (forwardX * -factorY + rightX * factorX) * moveSpeed;
        velocityZ = (forwardZ * -factorY + rightZ * factorX) * moveSpeed;
      } else if (joyTouchId == -1 && tx < width/2 && id != jumpTouchId && id != lookTouchId) {
        joyTouchId = id;
        joystickActive = true;
        joyTouchX = tx;
        joyTouchY = ty;
        joyCurrentX = tx;
        joyCurrentY = ty;
        foundJoyTouch = true;
      } else if (id == jumpTouchId) {
        foundJumpTouch = true;
        if (isGrounded) velocityY = jumpStrength;
      } else if (jumpTouchId == -1 && dist(tx, ty, jumpBtnX, jumpBtnY) < jumpBtnR && id != joyTouchId && id != lookTouchId) {
        jumpTouchId = id;
        foundJumpTouch = true;
        if (isGrounded) velocityY = jumpStrength;
      } else if (id == lookTouchId) {
        foundLookTouch = true;
        playerYaw -= (tx - lastLookX) * 0.004;
        playerPitch += (ty - lastLookY) * 0.004;
        playerPitch = constrain(playerPitch, -PI/2.5, PI/2.5);
        lastLookX = tx;
        lastLookY = ty;
      } else if (lookTouchId == -1 && tx >= width/2 && dist(tx, ty, jumpBtnX, jumpBtnY) > jumpBtnR && id != joyTouchId && id != jumpTouchId) {
        lookTouchId = id;
        lastLookX = tx;
        lastLookY = ty;
        foundLookTouch = true;

        isMining = true;
        miningTriggered = false;
        mineStartTime = millis();
        mineStartPointX = tx;
        mineStartPointY = ty;
      }
    }

    if (!foundJoyTouch) {
      joyTouchId = -1;
      joystickActive = false;
    }
    if (!foundJumpTouch) {
      jumpTouchId = -1;
    }
    if (!foundLookTouch) {
      if (isMining && !miningTriggered && (millis() - mineStartTime < 250) && dist(lastLookX, lastLookY, mineStartPointX, mineStartPointY) < 25) {
        tryPlaceBlock();
      }
      lookTouchId = -1;
      isMining = false;
      miningTriggered = false;
    }

    if (lookTouchId != -1 && isMining) {
      if (!miningTriggered && (millis() - mineStartTime > 250) && dist(lastLookX, lastLookY, mineStartPointX, mineStartPointY) < 25) {
        miningTriggered = true;
      }
      if (miningTriggered && lastTargetX != -1 && lastTargetY != -1 && lastTargetZ != -1) {
        if (lastTargetY > 0) {
          world[lastTargetX][lastTargetY][lastTargetZ] = 0;
          worldNeedsRebuild = true;
        }
      }
    }
  } else {
    // === НАВИГАЦИЯ 3D РЕДАКТОРА (СПЕКТАТОР) ===
    if (touches.length == 1) {
      if (lookTouchId == -1) {
        lookTouchId = touches[0].id;
        lastLookX = touches[0].x;
        lastLookY = touches[0].y;
      } else {
        freeCamYaw -= (mouseX - pmouseX) * 0.005;
        freeCamPitch += (mouseY - pmouseY) * 0.005;
        freeCamPitch = constrain(freeCamPitch, -PI/2.1, PI/2.1);
      }
      lastTouchCX = -1;
      lastPinchDist = -1;
    } else if (touches.length == 2) {
      lookTouchId = -1;

      float cx = (touches[0].x + touches[1].x) / 2.0;
      float cy = (touches[0].y + touches[1].y) / 2.0;
      float d = dist(touches[0].x, touches[0].y, touches[1].x, touches[1].y);

      if (lastTouchCX > 0 && lastPinchDist > 0) {
        float forwardX = -sin(freeCamYaw) * cos(freeCamPitch);
        float forwardY = sin(freeCamPitch);
        float forwardZ = -cos(freeCamYaw) * cos(freeCamPitch);

        float rightX = cos(freeCamYaw);
        float rightZ = -sin(freeCamYaw);

        // 1. PINCH (зум): вперед/назад вдоль взгляда
        float pinchDiff = d - lastPinchDist;
        freeCamX += forwardX * pinchDiff * 0.4;
        freeCamY += forwardY * pinchDiff * 0.4;
        freeCamZ += forwardZ * pinchDiff * 0.4;

        // 2. PAN (сдвиг двумя пальцами)
        float deltaCX = cx - lastTouchCX;
        float deltaCY = cy - lastTouchCY;

        freeCamX -= rightX * deltaCX * 0.3;
        freeCamZ -= rightZ * deltaCX * 0.3;

        freeCamY -= deltaCY * 0.3;
      }

      lastTouchCX = cx;
      lastTouchCY = cy;
      lastPinchDist = d;
    } else {
      lookTouchId = -1;
      lastTouchCX = -1;
      lastPinchDist = -1;
    }
  }
}

void tryPlaceBlock() {
  if (lastTargetX != -1 && sideHit != -1) {
    int newX = lastTargetX;
    int newY = lastTargetY;
    int newZ = lastTargetZ;
    if (sideHit == 0) newZ++;
    if (sideHit == 1) newZ--;
    if (sideHit == 2) newY++;
    if (sideHit == 3) newY--;
    if (sideHit == 4) newX++;
    if (sideHit == 5) newX--;

    if (newX >= 0 && newX < WORLD_W && newY >= 0 && newY < WORLD_H && newZ >= 0 && newZ < WORLD_D) {
      float offsetX = (WORLD_W / 2.0) * blockSize;
      float offsetZ = (WORLD_D / 2.0) * blockSize;
      float bx = newX * blockSize - offsetX + blockSize/2;
      float by = -newY * blockSize - blockSize/2;
      float bz = newZ * blockSize - offsetZ + blockSize/2;

      boolean intersectX = (playerX + playerSize/2 > bx - blockSize/2) && (playerX - playerSize/2 < bx + blockSize/2);
      boolean intersectY = (playerY + playerHeight/2 > by - blockSize/2) && (playerY - playerHeight/2 < by + blockSize/2);
      boolean intersectZ = (playerZ + playerSize/2 > bz - blockSize/2) && (playerZ - playerSize/2 < bz + blockSize/2);

      if (!(intersectX && intersectY && intersectZ)) {
        world[newX][newY][newZ] = 1;
        worldNeedsRebuild = true;
      }
    }
  }
}

void checkTargetBlock() {
  lastTargetX = -1;
  lastTargetY = -1;
  lastTargetZ = -1;
  sideHit = -1;
  if (!isControllingPlayer) return;

  float cx = playerX;
  float cy = playerY - playerHeight/4;
  float cz = playerZ;
  float lookX = -sin(playerYaw) * cos(playerPitch);
  float lookY = sin(playerPitch);
  float lookZ = -cos(playerYaw) * cos(playerPitch);

  float step = 0.4;
  float maxDist = blockSize * 6.0;
  float offsetX = (WORLD_W / 2.0) * blockSize;
  float offsetZ = (WORLD_D / 2.0) * blockSize;

  for (float d = 0; d < maxDist; d += step) {
    cx += lookX * step;
    cy += lookY * step;
    cz += lookZ * step;
    int mapX = floor((cx + offsetX) / blockSize);
    int mapY = floor((-cy) / blockSize);
    int mapZ = floor((cz + offsetZ) / blockSize);

    if (hasBlock(mapX, mapY, mapZ)) {
      lastTargetX = mapX;
      lastTargetY = mapY;
      lastTargetZ = mapZ;
      float bx = mapX * blockSize - offsetX + blockSize/2;
      float by = -mapY * blockSize - blockSize/2;
      float bz = mapZ * blockSize - offsetZ + blockSize/2;

      float diffX = cx - bx;
      float diffY = cy - by;
      float diffZ = cz - bz;
      float absX = abs(diffX);
      float absY = abs(diffY);
      float absZ = abs(diffZ);

      if (absX > absY && absX > absZ) sideHit = (diffX > 0) ? 4 : 5;
      else if (absY > absX && absY > absZ) sideHit = (diffY > 0) ? 3 : 2;
      else sideHit = (diffZ > 0) ? 0 : 1;
      break;
    }
  }
}

void mouseReleased() {
  if (mouseX > pauseBtnX && mouseX < pauseBtnX + pauseBtnW && mouseY > pauseBtnY && mouseY < pauseBtnY + pauseBtnH) {
    isPaused = !isPaused;
    return;
  }

  if (isPaused) {
    float menuW = 380;
    float menuH = 260;
    float mx = width/2 - menuW/2;
    float my = height/2 - menuH/2;
    if (mouseX > mx + 40 && mouseX < mx + menuW - 40) {
      if (mouseY > my + 95 && mouseY < my + 150) {
        isControllingPlayer = !isControllingPlayer;
        isPaused = false;
        lookTouchId = -1;

        freeCamX = playerX;
        freeCamY = playerY - playerHeight/4;
        freeCamZ = playerZ;
        freeCamYaw = playerYaw;
        freeCamPitch = playerPitch;
      }
      if (mouseY > my + 170 && mouseY < my + 225) {
        respawnPlayer();
        isPaused = false;
        lookTouchId = -1;
      }
    }
  }
}

boolean hasBlock(int x, int y, int z) {
  if (x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D) return false;
  return world[x][y][z] == 1;
}

void generateCleanTextures() {
  textureTop = createImage(16, 16, RGB);
  textureBottom = createImage(16, 16, RGB);
  textureSide = createImage(16, 16, RGB);

  textureTop.loadPixels();
  textureBottom.loadPixels();
  textureSide.loadPixels();

  // Детерминированный шум через noise() с фиксированным seed
  noiseSeed(42);

  for (int y = 0; y < 16; y++) {
    for (int x = 0; x < 16; x++) {
      int idx = y * 16 + x;

      float grassVar = 0.92 + noise(x * 0.3, y * 0.3) * 0.16;
      float earthVar = 0.88 + noise(x * 0.4 + 100, y * 0.4 + 100) * 0.24;
      float speckle = noise(x * 0.7 + 200, y * 0.7 + 200);

      // Верх: трава
      textureTop.pixels[idx] = color(55 * grassVar, 185 * grassVar, 45 * grassVar);

      // Низ: земля
      if (speckle > 0.65) {
        textureBottom.pixels[idx] = color(125 * earthVar, 105 * earthVar, 90 * earthVar);
      } else {
        textureBottom.pixels[idx] = color(100 * earthVar, 75 * earthVar, 50 * earthVar);
      }

      // Бок: трава сверху, земля снизу
      float sideSpeckle = noise(x * 0.7 + 300, y * 0.7 + 300);
      if (y < 4 || (y == 4 && (x % 3 == 0 || x % 5 == 1))) {
        textureSide.pixels[idx] = color(55 * grassVar, 175 * grassVar, 45 * grassVar);
      } else {
        if (sideSpeckle > 0.65) {
          textureSide.pixels[idx] = color(125 * earthVar, 105 * earthVar, 90 * earthVar);
        } else {
          textureSide.pixels[idx] = color(100 * earthVar, 75 * earthVar, 50 * earthVar);
        }
      }
    }
  }

  textureTop.updatePixels();
  textureBottom.updatePixels();
  textureSide.updatePixels();
}

void drawUI() {
  hint(DISABLE_DEPTH_TEST);
  camera();
  noLights();

  noStroke();
  fill(md3BgColor);
  rect(pauseBtnX, pauseBtnY, pauseBtnW, pauseBtnH, 16);
  fill(255, 230);
  textAlign(CENTER, CENTER);
  textSize(24);
  text("||", pauseBtnX + pauseBtnW/2, pauseBtnY + pauseBtnH/2 - 2);

  if (isPaused) {
    fill(0, 130);
    rect(0, 0, width, height);
    float menuW = 380;
    float menuH = 260;
    float mx = width/2 - menuW/2;
    float my = height/2 - menuH/2;
    fill(md3BgColor);
    rect(mx, my, menuW, menuH, 28);

    fill(255, 240);
    textSize(24);
    text("Пауза", width/2, my + 45);
    fill(255, 20);
    rect(mx + 40, my + 95, menuW - 80, 55, 16);
    fill(255, 220);
    textSize(16);
    text("Режим: " + (isControllingPlayer ? "ИГРОК" : "РЕДАКТОР"), width/2, my + 122);

    fill(255, 20);
    rect(mx + 40, my + 170, menuW - 80, 55, 16);
    fill(255, 220);
    text("РЕСПАВН", width/2, my + 197);
  } else {
    if (isControllingPlayer) {
      noStroke();
      fill(md3BgColor);
      ellipse(jumpBtnX, jumpBtnY, jumpBtnR * 2, jumpBtnR * 2);
      fill(255, 240);
      textSize(18);
      text("JUMP", jumpBtnX, jumpBtnY);

      if (joystickActive) {
        fill(255, 15);
        ellipse(joyTouchX, joyTouchY, joySize, joySize);
        float dx = joyCurrentX - joyTouchX;
        float dy = joyCurrentY - joyTouchY;
        float len = sqrt(dx*dx + dy*dy);
        if (len > joySize/2) {
          dx = (dx / len) * (joySize/2);
          dy = (dy / len) * (joySize/2);
        }

        fill(255, 50);
        ellipse(joyTouchX, joyTouchY, joySize * 0.4, joySize * 0.4);
        fill(255, 180);
        ellipse(joyTouchX + dx, joyTouchY + dy, joySubSize, joySubSize);
      }

      stroke(255, 180);
      strokeWeight(2.5);
      line(width/2 - 12, height/2, width/2 + 12, height/2);
      line(width/2, height/2 - 12, width/2, height/2 + 12);
    } else {
      float infoW = 540;
      float infoH = 45;
      noStroke();
      fill(md3BgColor);
      rect(width - infoW - 30, 30, infoW, infoH, 12);
      fill(255, 200);
      textSize(14);
      textAlign(CENTER, CENTER);
      text("1 палец — обзор; 2 пальца: щипок — зум, сдвиг — перемещение по осям экрана", width - infoW/2 - 30, 30 + infoH/2);
    }
  }

  textAlign(LEFT, BASELINE);
  hint(ENABLE_DEPTH_TEST);
}
