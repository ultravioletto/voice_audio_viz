// ============================================================
//  ParticleA — famiglia "uomo": quadrato rigido.
//  Niente soft-body, niente vertici deformabili: solo un
//  rettangolo riempito che ruota dolcemente.
//  Attratta dal quadrato grande (attrattore).
// ============================================================

class ParticleA extends Particle {
  float rotation;
  float rotSpeed;

  ParticleA(float x, float y) {
    super(x, y,
          random(7, 15),       // raggio (semi-lato del quadrato) — scalato 1.5x per 1080p
          lerpColor(colAmin, colAmax, random(1)));   // pesca nel range famiglia A
    rotation = random(TWO_PI);
    rotSpeed = random(-0.01, 0.01);
  }

  void applyAttractor(Attractor att, float amp) {
    this.currentAmp = amp;   // memorizza per collisionMass()
    PVector dir = PVector.sub(att.pos, pos);
    float d = dir.mag();
    if (d < 1) return;
    dir.normalize();
    // Silenzio attrae, parlato respinge (regola Bruno 2026-05-20).
    // Solo amp della propria famiglia.
    float k = 0.06 - amp * 1.1;
    if (k > 0) {
      float close = constrain(d / 60.0, 0, 1);
      dir.mult(k * close);
    } else {
      dir.mult(k);
    }
    vel.add(dir);
  }

  void update(float amp) {
    integrate();
    // rotazione leggera, accelerata dall'ampiezza della voce uomo
    rotation += rotSpeed + amp * 0.04;
  }

  void display() {
    if (preserveIdentity) {
      contaminate(baseColor, 0.02);   // ritorno al sé
    }

    pushMatrix();
    translate(pos.x, pos.y);
    rotate(rotation);

    // bianco quando l'onda passa: blend RGB tra currentColor e bianco puro.
    // whiteAmt = 1 → bianco pieno; whiteAmt = 0 → currentColor normale.
    color c = lerpColor(currentColor, color(255), whiteAmt);
    fill(c, 210);
    noStroke();

    rectMode(CENTER);
    rect(0, 0, radius * 2, radius * 2);
    rectMode(CORNER);   // ripristina per drawDebug/drawZones

    popMatrix();
  }
}
