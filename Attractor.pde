// ============================================================
//  Attractor — punto attrattore per una famiglia.
//  isSquare = true  -> rendering quadrato (famiglia A)
//  isSquare = false -> rendering cerchio  (famiglia B)
//  Posizione può andare in drift lento (feature audio lente,
//  qui simulato con rumore di Perlin temporale).
// ============================================================

class Attractor {
  PVector pos;
  PVector basePos;
  boolean isSquare;
  float size = 90;   // 1.5x per 1920×1080 (era 60 a 1280×720)
  float noiseOffsetX, noiseOffsetY;
  // bound dentro cui l'attrattore può vagare (di default tutto lo schermo
  // con margine, ma in setup() vengono ristretti alle metà di competenza:
  // A → metà sinistra, B → metà destra).
  float xMin, xMax, yMin, yMax;

  Attractor(float x, float y, boolean isSquare) {
    pos = new PVector(x, y);
    basePos = new PVector(x, y);
    this.isSquare = isSquare;
    noiseOffsetX = random(1000);
    noiseOffsetY = random(1000);
    // default: tutto lo schermo con 80px di margine
    xMin = 80;  xMax = width  - 80;
    yMin = 80;  yMax = height - 80;
  }

  // Restringi il rettangolo entro cui l'attrattore può vagare.
  // Usato in setup() per confinare ogni attrattore alla sua metà schermo.
  void setBounds(float xMin, float xMax, float yMin, float yMax) {
    this.xMin = xMin; this.xMax = xMax;
    this.yMin = yMin; this.yMax = yMax;
  }

  // Drift organico dentro il rettangolo [xMin..xMax, yMin..yMax].
  // Due ottave di Perlin (60% lenta + 40% rapida): la lenta dà la
  // traiettoria principale, la rapida aggiunge piccole esitazioni che
  // spezzano la regolarità.
  // `seed` separa le traiettorie dei due attrattori.
  void driftSlowly(float seed) {
    float tSlow = (frameCount * 0.0015) + seed;
    float tFast = (frameCount * 0.0045) + seed;

    float nx = noise(tSlow + noiseOffsetX)         * 0.6
             + noise(tFast + noiseOffsetX + 50.0)  * 0.4;
    float ny = noise(tSlow + noiseOffsetY + 100.0) * 0.6
             + noise(tFast + noiseOffsetY + 150.0) * 0.4;

    nx = constrain(nx, 0, 1);
    ny = constrain(ny, 0, 1);

    pos.x = lerp(xMin, xMax, nx);
    pos.y = lerp(yMin, yMax, ny);
  }

  // ============================================================
  //  COLLISIONE ATTRATTORE-PARTICELLA
  //  L'attrattore è un "muro" a massa infinita: la particella viene
  //  spinta fuori e la sua velocità si riflette lungo la normale.
  //  L'attrattore non si sposta — segue solo il drift.
  //  applyImpulse: se true (iter 0) applica anche la riflessione di
  //  velocità; in iter 1..N solo la separazione di posizione.
  // ============================================================
  final float RESTITUTION = 0.6;   // 0=sticky, 1=perfettamente elastico

  void collideParticle(Particle p, boolean applyImpulse) {
    if (isSquare) collideAsSquare(p, applyImpulse);
    else          collideAsCircle(p, applyImpulse);
  }

  void collideAsCircle(Particle p, boolean applyImpulse) {
    float r = size * 0.5;              // raggio collisione = 30
    float dx = p.pos.x - pos.x;
    float dy = p.pos.y - pos.y;
    float d  = sqrt(dx*dx + dy*dy);
    float minDist = p.radius + r;
    if (d < minDist && d > 0.01) {
      float nx = dx / d, ny = dy / d;
      float overlap = minDist - d;
      p.pos.x += nx * overlap;          // separazione piena (attrattore immobile)
      p.pos.y += ny * overlap;
      if (applyImpulse) {
        float vDotN = p.vel.x * nx + p.vel.y * ny;
        if (vDotN < 0) {                // solo se la particella entra nel muro
          float impulse = (1.0 + RESTITUTION) * vDotN;
          p.vel.x -= nx * impulse;
          p.vel.y -= ny * impulse;
        }
      }
    }
  }

  void collideAsSquare(Particle p, boolean applyImpulse) {
    float h = size * 0.5;
    // punto più vicino dell'AABB al centro della particella
    float cx = constrain(p.pos.x, pos.x - h, pos.x + h);
    float cy = constrain(p.pos.y, pos.y - h, pos.y + h);
    float dx = p.pos.x - cx;
    float dy = p.pos.y - cy;
    float d2 = dx*dx + dy*dy;
    if (d2 < p.radius * p.radius) {
      float nx, ny, overlap;
      if (d2 > 0.0001) {
        float d = sqrt(d2);
        nx = dx / d; ny = dy / d;
        overlap = p.radius - d;
      } else {
        // centro particella dentro l'AABB (es. attrattore l'ha passata sopra):
        // spingi verso il bordo più vicino
        float dL = p.pos.x - (pos.x - h);
        float dR = (pos.x + h) - p.pos.x;
        float dT = p.pos.y - (pos.y - h);
        float dB = (pos.y + h) - p.pos.y;
        float m = min(min(dL, dR), min(dT, dB));
        if      (m == dL) { nx = -1; ny =  0; }
        else if (m == dR) { nx =  1; ny =  0; }
        else if (m == dT) { nx =  0; ny = -1; }
        else              { nx =  0; ny =  1; }
        overlap = m + p.radius;
      }
      p.pos.x += nx * overlap;
      p.pos.y += ny * overlap;
      if (applyImpulse) {
        float vDotN = p.vel.x * nx + p.vel.y * ny;
        if (vDotN < 0) {
          float impulse = (1.0 + RESTITUTION) * vDotN;
          p.vel.x -= nx * impulse;
          p.vel.y -= ny * impulse;
        }
      }
    }
  }

  // amp è l'ampiezza istantanea del PROPRIO canale (ampLs per A, ampRs per B).
  // Stesso mapping dei VU meter di debug: constrain(amp * 8, 0, 1).
  // A amp=0 il fill è nero (≈ background); a amp≈0.125 il fill raggiunge
  // il colore pieno di famiglia.
  void display(float amp) {
    float k = constrain(amp * 8.0, 0, 1);
    // i 4 colori (min/max per famiglia) sono globali in voice_audio_viz.pde
    color cMin = isSquare ? colAmin : colBmin;
    cMin = color (0,0,0);
    color cMax = isSquare ? colAmax : colBmax;
    color fillColor = lerpColor(cMin, cMax, k);

    fill(fillColor);
    stroke(255, 60);
    strokeWeight(1);
    if (isSquare) {
      rectMode(CENTER);
      rect(pos.x, pos.y, size, size);
      rectMode(CORNER);
    } else {
      ellipse(pos.x, pos.y, size, size);
    }

    // cornice esterna sfumata: solo outline, niente fill
    noFill();
    stroke(255, 25);
    if (isSquare) {
      rectMode(CENTER);
      rect(pos.x, pos.y, size * 1.6, size * 1.6);
      rectMode(CORNER);  // ripristina per debug overlay e zone
    } else {
      ellipse(pos.x, pos.y, size * 1.6, size * 1.6);
    }
    noStroke();
  }
}
