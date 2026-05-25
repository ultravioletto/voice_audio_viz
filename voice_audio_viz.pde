// ============================================================
//  VOICE AUDIO VIZ — prototipo drammaturgico
//  Sistema di particelle soft-body per visualizzare un dialogo
//  uomo / donna a partire da un file audio stereo.
//
//  Canale L  -> Famiglia A (uomo, forme spigolose, attrattore quadrato)
//  Canale R  -> Famiglia B (donna, forme morbide, attrattore cerchio)
//
//  Lo scopo del prototipo NON è essere bello, è VALIDARE la
//  drammaturgia: i picchi audio cambiano il comportamento delle
//  particelle in modo leggibile? Le quattro modalità di
//  interazione restituiscono significati diversi?
//
//  Tasti:
//    SPACE   pausa/riprendi audio
//    R       reset particelle
//    1..4    modalità interazione (vedi sotto)
//    I       toggle identità persistente vs contaminazione
//    Z       mostra/nascondi zone (uomo / contatto / donna)
//    D       overlay debug (ampiezze, stato drammaturgico)
//    +/-     numero particelle per famiglia
//    A/S     attrattori statici / mobili
//    L       loop audio on/off
//
//  Modalità di interazione (priorità di decisione #1):
//    1  ELASTICA          rimbalzo pulito (corpi rigidi)
//    2  ANELASTICA        energia assorbita al contatto
//    3  SCAMBIO           contaminazione cromatica al contatto
//    4  REPULSIVA         conflitto, overlap genera repulsione forte
// ============================================================

import ddf.minim.*;
import ddf.minim.analysis.*;
import java.util.HashSet;

// ============================================================
//  MODALITÀ RENDER OFFLINE
//  true  = sketch carica l'audio come buffer, gira il più veloce
//          possibile, salva PNG numerati e esce a fine audio.
//          frameCount → range di sample → ampL/R per frame.
//          Output: voice_audio_viz/frames/####.png
//  false = comportamento normale live (Minim player + Minim FFT).
//  Per esportare: setta true, Run; quando finisce, riporta a false.
// ============================================================
boolean offlineRender = false;
int     renderFps     = 60;
String  renderOutDir  = "frames";
// stato render (popolato in setup quando offlineRender=true)
float[] bufL, bufR;
float   bufSampleRate   = 44100;
int     samplesPerFrame = 735;     // 44100/60 default, ricalcolato in setup
int     totalFrames     = 0;

Minim minim;
AudioPlayer player;
FFT fftL, fftR;
boolean audioLoaded = false;

ArrayList<ParticleA> familyA;
ArrayList<ParticleB> familyB;
Attractor attractorA;  // quadrato
Attractor attractorB;  // cerchio

// ---- COLORI (cinque slot da tweakare a mano) ----
// bgCol     : background dello sketch
// colAmin   : attrattore uomo a SILENZIO (amp=0)        — di solito nero/scuro
// colAmax   : attrattore uomo a PICCO    (amp≈0.125+)   — colore di famiglia A
// colBmin   : attrattore donna a SILENZIO
// colBmax   : attrattore donna a PICCO                  — colore di famiglia B
// Lerp k = constrain(amp * 8, 0, 1), stesso mapping dei VU meter.
color bgCol   = color(25,25,25);
color colAmin = color(0,   0,   0);
color colAmax = color(255, 3,  129);
color colBmin = color(0,   0,   0);
color colBmax = color(80,  160, 220);

// ---- parametri drammaturgici (tweakable runtime) ----
int particlesPerFamily = 575;
int interactionMode    = 2;     // 1..4
boolean preserveIdentity = true; // false = contaminazione progressiva
boolean showZones       = false;
boolean showDebug       = false;
boolean attractorsMobile = true;   // drift organico su tutto lo schermo
boolean loopAudio       = true;

// ---- ampiezze e stato ----
float ampL = 0, ampR = 0;          // ampiezze istantanee per canale
float ampLs = 0, ampRs = 0;        // versione smussata
float speakThreshold = 0.03;       // soglia "sta parlando" — bassa per voce reale
float dialogueIntensity = 0;       // max(ampLs, ampRs) — usata per "rilasciare" l'attrattore
String dramaState = "SILENZIO";

// ---- riferimenti spaziali ----
float zoneAx, zoneBx, zoneContactStart, zoneContactEnd;

// ---- turbulence field (ambient flow Perlin che agita tutte le particelle) ----
// Strength = intensità della spinta per frame. Da tenere bassa: a 0.03 è già
// visibile, oltre 0.05 le forze dell'attrattore vengono sovrastate.
float turbStrength  = 0.025;
// Scale = inverso della "lunghezza d'onda" del campo. Piccolo = field a celle
// larghe (movimento di gruppo). Grande = vortici fitti (movimento caotico).
float turbScale     = 0.0024;   // 1.5x meno fitto per 1920×1080
// Quanto velocemente il field evolve nel tempo (z del noise 3D).
float turbTimeScale = 0.004;

// ---- onde concentriche (sasso nello stagno) ----
// Spawnate sull'onset (silenzio → parlato) del canale corrispondente.
// Dipingono di bianco le particelle della PROPRIA famiglia che vengono
// attraversate dalla banda. La pittura sfuma via WHITE_DECAY in Particle.
// Valori scalati 1.5x per 1920×1080 (vs precedenti 720p).
// NOTA: WAVE_MAX_RADIUS era tuo tuning a 500, scalato a 750 — se non
// suona giusto rimetti il valore che vuoi.
final float WAVE_SPEED        = 9.0;    // px/frame — ~540 px/s a 60fps
final float WAVE_BAND_WIDTH   = 75.0;   // spessore della banda che dipinge
final float WAVE_MAX_RADIUS   = 750.0;  // oltre questo l'onda muore
final float WHITE_DECAY       = 0.97;   // per frame; ~1.5s per dimezzarsi
ArrayList<Wave> wavesA = new ArrayList<Wave>();
ArrayList<Wave> wavesB = new ArrayList<Wave>();
boolean wasSpeakingL = false;   // stato precedente per onset detection
boolean wasSpeakingR = false;

// ---- audio file ----
// Metti il tuo file qui: voice_audio_viz/data/Sequence 01.mp3 (stereo L=uomo, R=donna)
String audioFileName = "Sequence 01.mp3";

// settings() è dove Processing 3+ vuole size/smooth/pixelDensity.
// Renderer JAVA2D (default, senza terzo argomento): più compatibile di P2D
// per saveFrame intenso e init a 1080p. Per più velocità si può provare
// P2D, ma a 1080p con saveFrame può dare JOGL FPSAWTAnimator timeout.
void settings() {
  size(1920, 1080, P2D);
//  fullScreen(P2D,2);
  smooth(4);
  pixelDensity(1);
}

void setup() {
  frameRate(60);

  // seed deterministici: in render offline garantiscono che lo stesso
  // sketch produca sempre lo stesso video. In live sono innocui.
  randomSeed(42);
  noiseSeed(42);

  defineZones();

  // attrattori — ognuno confinato alla sua metà schermo (A sinistra, B destra)
  float marginAttr = 120;   // 1.5x rispetto a 720p
  attractorA = new Attractor(width * 0.25, height * 0.5, true);   // quadrato a sinistra
  attractorA.setBounds(marginAttr, width * 0.5,
                       marginAttr, height - marginAttr);
  attractorB = new Attractor(width * 0.75, height * 0.5, false);  // cerchio a destra
  attractorB.setBounds(width * 0.5, width - marginAttr,
                       marginAttr, height - marginAttr);

  initParticles();

  // audio: live vs render offline
  minim = new Minim(this);
  if (offlineRender) {
    setupOfflineAudio();
  } else {
    try {
      player = minim.loadFile(audioFileName, 1024);
      if (player != null) {
        audioLoaded = true;
        if (loopAudio) player.loop(); else player.play();
        player.pause();
        fftL = new FFT(player.bufferSize(), player.sampleRate());
        fftR = new FFT(player.bufferSize(), player.sampleRate());
      }
    } catch (Exception e) {
      audioLoaded = false;
      println("Audio non trovato: " + audioFileName);
      println("Metti il file in voice_audio_viz/data/" + audioFileName);
      println("Per ora simulo l'audio con tastiera: tieni A (uomo) o L (donna)");
    }
  }
}

// Carica l'audio come buffer raw per il render offline.
// minim.loadFileIntoBuffer riempie un MultiChannelBuffer con tutti i sample
// e ritorna il sample rate. Da lì calcoliamo quanti sample servono per ogni
// frame video (a renderFps) e la durata totale in frame.
void setupOfflineAudio() {
  MultiChannelBuffer buf = new MultiChannelBuffer(1, 1);
  bufSampleRate = minim.loadFileIntoBuffer(audioFileName, buf);
  if (bufSampleRate <= 0) {
    println("RENDER: audio non caricato (" + audioFileName + ") — aborto.");
    exit();
    return;
  }
  bufL = buf.getChannel(0);
  bufR = (buf.getChannelCount() > 1) ? buf.getChannel(1) : bufL;
  samplesPerFrame = round(bufSampleRate / renderFps);
  totalFrames = bufL.length / samplesPerFrame;
  audioLoaded = false;   // disabilita la pipeline live
  println("RENDER offline:");
  println("  file       : " + audioFileName);
  println("  sampleRate : " + bufSampleRate);
  println("  spf        : " + samplesPerFrame);
  println("  totFrame   : " + totalFrames
        + "  (" + nf(totalFrames / (float) renderFps, 1, 2) + "s @ "
        + renderFps + "fps)");
  println("  output     : voice_audio_viz/" + renderOutDir + "/####.png");
}

void draw() {
  
  background(bgCol);
if(frameCount > 60*10 && !player.isPlaying()){
  player.play();
  return;
  }
  updateAudio();
  updateDramaState();
  detectOnsetsAndSpawnWaves();   // se silenzio→parlato spawna un'onda

  if (attractorsMobile) {
    attractorA.driftSlowly(0);
    attractorB.driftSlowly(10000);
  }

  if (showZones) drawZones();

  attractorA.display(ampLs);
  attractorB.display(ampRs);

  // ---- update fisico ----
  // 1. forze da attrattori (ognuno agisce solo sulla propria famiglia)
  //    + turbulence field globale (agita tutte le particelle)
  for (ParticleA p : familyA) { p.applyAttractor(attractorA, ampLs); applyTurbulence(p); }
  for (ParticleB p : familyB) { p.applyAttractor(attractorB, ampRs); applyTurbulence(p); }

  // 2. collisioni — UNICO punto di contatto fra le famiglie A e B.
  //    Niente forze a distanza fra A e B: il dialogo passa solo per
  //    contatto fisico, modulato dalle 4 modalità di collisione.
  resolveCollisions();

  // 3. onde: avanzano e dipingono di bianco le particelle della
  //    propria famiglia attraversate dal fronte.
  updateAndPaintWaves();

  // 4. integrazione e disegno particelle
  for (ParticleA p : familyA) { p.update(ampLs); p.display(); }
  for (ParticleB p : familyB) { p.update(ampRs); p.display(); }

  // 5. disegno onde SOPRA le particelle (cerchi bianchi che si espandono)
  for (Wave w : wavesA) w.display();
  for (Wave w : wavesB) w.display();

  if (showDebug) drawDebug();

  // ---- export PNG sequenziali in modalità render offline ----
  if (offlineRender) {
    saveFrame(renderOutDir + "/####.jpg");
    if (frameCount % 60 == 0) {
      println("frame " + frameCount + "/" + totalFrames
            + "  (" + nf(100.0 * frameCount / totalFrames, 1, 1) + "%)");
    }
    if (frameCount >= totalFrames) {
      println("RENDER finito: " + totalFrames + " PNG in voice_audio_viz/"
            + renderOutDir + "/");
      exit();
    }
  }
}

// ============================================================
//  TURBULENCE FIELD — flow field Perlin globale
//  Stessa "atmosfera" per tutte le particelle (sia A sia B):
//  l'angolo della spinta è dato da noise(x, y, t) * TWO_PI * 2,
//  la forza è turbStrength (costante). Sommato a vel.
// ============================================================
void applyTurbulence(Particle p) {
  float t = frameCount * turbTimeScale;
  // moltiplico per 2 il giro per ottenere vortici (l'output di noise
  // copre [0,1] → angolo [0, 4*PI], spesso = due vortici per "cella")
  float angle = noise(p.pos.x * turbScale,
                      p.pos.y * turbScale,
                      t) * TWO_PI * 2;
  p.vel.x += cos(angle) * turbStrength;
  p.vel.y += sin(angle) * turbStrength;
}

// ============================================================
//  ONDE — onset detection + spawn + update
//  Onset = transizione silenzio→parlato sul canale corrispondente.
//  Soglia: speakThreshold (la stessa di dramaState).
//  Centro dell'onda = posizione dell'attrattore IN QUEL MOMENTO,
//  poi resta fissa (sasso nello stagno: lo splash non insegue il
//  sasso, e l'attrattore continua a derivare via).
// ============================================================
void detectOnsetsAndSpawnWaves() {
  boolean speakingL = ampLs > speakThreshold;
  boolean speakingR = ampRs > speakThreshold;
  if (speakingL && !wasSpeakingL) wavesA.add(new Wave(attractorA.pos));
  if (speakingR && !wasSpeakingR) wavesB.add(new Wave(attractorB.pos));
  wasSpeakingL = speakingL;
  wasSpeakingR = speakingR;
}

void updateAndPaintWaves() {
  // family-private: l'onda di A dipinge solo familyA, idem per B
  for (Wave w : wavesA) w.paintA(familyA);
  for (Wave w : wavesB) w.paintB(familyB);
  // rimuovi le onde "morte" (raggio oltre il massimo)
  for (int i = wavesA.size() - 1; i >= 0; i--) if (wavesA.get(i).dead()) wavesA.remove(i);
  for (int i = wavesB.size() - 1; i >= 0; i--) if (wavesB.get(i).dead()) wavesB.remove(i);
}

// ============================================================
//  AUDIO
// ============================================================
void updateAudio() {
  if (offlineRender && bufL != null) {
    // OFFLINE: leggo la finestra di sample che compete a questo frame.
    // Stesso RMS della pipeline live, ma su un range fisso del file
    // anziché sul buffer corrente del player. Sync perfetto per costruzione.
    int start = frameCount * samplesPerFrame;
    int end   = min(start + samplesPerFrame, bufL.length);
    int n     = end - start;
    if (n > 0) {
      float sumL = 0, sumR = 0;
      for (int i = start; i < end; i++) {
        sumL += bufL[i] * bufL[i];
        sumR += bufR[i] * bufR[i];
      }
      ampL = sqrt(sumL / n);
      ampR = sqrt(sumR / n);
    } else {
      ampL = 0; ampR = 0;
    }
  } else if (audioLoaded && player != null) {
    // LIVE: RMS sul buffer corrente del player
    float sumL = 0, sumR = 0;
    int n = player.bufferSize();
    for (int i = 0; i < n; i++) {
      sumL += player.left.get(i)  * player.left.get(i);
      sumR += player.right.get(i) * player.right.get(i);
    }
    ampL = sqrt(sumL / n);
    ampR = sqrt(sumR / n);
    // spettro (utile in futuro per centroide/onset, non usato qui)
    fftL.forward(player.left);
    fftR.forward(player.right);
  } else {
    // fallback tastiera
    ampL = keysPressed.contains('a') || keysPressed.contains('A') ? 0.25 : 0;
    ampR = keysPressed.contains('l') || keysPressed.contains('L') ? 0.25 : 0;
  }
  // smoothing per evitare jitter visivo
  ampLs = lerp(ampLs, ampL, 0.18);
  ampRs = lerp(ampRs, ampR, 0.18);
}

void updateDramaState() {
  boolean Lon = ampLs > speakThreshold;
  boolean Ron = ampRs > speakThreshold;
  if (!Lon && !Ron)       dramaState = "SILENZIO";
  else if (Lon && !Ron)   dramaState = "PARLA UOMO";
  else if (!Lon && Ron)   dramaState = "PARLA DONNA";
  else {
    float ratio = ampLs / max(ampRs, 0.001);
    if (ratio > 0.6 && ratio < 1.6) dramaState = "SOVRAPPOSIZIONE";
    else                            dramaState = "CONFLITTO";
  }
  // intensità di dialogo (0..1+) — alza per "rilasciare" l'attrattore di base.
  // moltiplicatore 6 perché ampLs vive intorno a 0.05-0.15 per parlato normale.
  dialogueIntensity = constrain(max(ampLs, ampRs) * 6.0, 0, 1);
}

// ============================================================
//  (Nessuna forza inter-famiglia a distanza — decisione Bruno
//   2026-05-20: le due famiglie si parlano solo per collisione.
//   Lo stato drammaturgico (PARLA UOMO / SOVRAPPOSIZIONE / ...)
//   resta come informazione visiva nell'overlay debug, ma non
//   pilota più alcuna forza. La voce agisce sull'attrattore
//   della propria famiglia, e basta.)
// ============================================================

// ============================================================
//  COLLISIONI — risoluzione iterativa con masse dinamiche
//  Quattro passate per frame. La prima applica anche l'impulso di
//  velocità (la "vera" collisione); le altre tre fanno SOLO la
//  separazione di posizione, per disincastrare cluster densi (es.
//  particelle pesanti ammucchiate sull'attrattore in silenzio).
// ============================================================
final int COLLISION_PASSES = 4;

void resolveCollisions() {
  for (int iter = 0; iter < COLLISION_PASSES; iter++) {
    boolean applyImpulse = (iter == 0);

    // A-A
    for (int i = 0; i < familyA.size(); i++)
      for (int j = i+1; j < familyA.size(); j++)
        collideSame(familyA.get(i), familyA.get(j), applyImpulse);
    // B-B
    for (int i = 0; i < familyB.size(); i++)
      for (int j = i+1; j < familyB.size(); j++)
        collideSame(familyB.get(i), familyB.get(j), applyImpulse);
    // A-B (cross family — qui contano le 4 modalità)
    for (ParticleA a : familyA)
      for (ParticleB b : familyB)
        collideCross(a, b, applyImpulse);

    // Attrattori vs tutte le particelle (entrambi gli attrattori vs entrambe
    // le famiglie). L'attrattore è un muro: la particella si separa, l'attrattore
    // non si muove. Se vuoi "family-private" cambia le due righe sotto in
    //   for (ParticleA p : familyA) attractorA.collideParticle(p, applyImpulse);
    //   for (ParticleB p : familyB) attractorB.collideParticle(p, applyImpulse);
    for (ParticleA p : familyA) {
      attractorA.collideParticle(p, applyImpulse);
      attractorB.collideParticle(p, applyImpulse);
    }
    for (ParticleB p : familyB) {
      attractorA.collideParticle(p, applyImpulse);
      attractorB.collideParticle(p, applyImpulse);
    }
  }
}

// Risoluzione mass-aware: il leggero si sposta di più, il pesante incassa
// meno impulso. weight = invMass / sum(invMass): w1+w2=1 (separazione piena).
void collideSame(Particle p1, Particle p2, boolean applyImpulse) {
  float dx = p2.pos.x - p1.pos.x;
  float dy = p2.pos.y - p1.pos.y;
  float d  = sqrt(dx*dx + dy*dy);
  float min = p1.radius + p2.radius;
  if (d < min && d > 0.01) {
    float overlap = min - d;
    float nx = dx / d, ny = dy / d;

    float invM1 = 1.0 / p1.collisionMass();
    float invM2 = 1.0 / p2.collisionMass();
    float sumInv = invM1 + invM2;
    float w1 = invM1 / sumInv;   // più alto = particella più leggera
    float w2 = invM2 / sumInv;

    p1.pos.x -= nx * overlap * w1;
    p1.pos.y -= ny * overlap * w1;
    p2.pos.x += nx * overlap * w2;
    p2.pos.y += ny * overlap * w2;

    if (applyImpulse) {
      float bounce = 0.35;
      p1.vel.x -= nx * 2.0 * bounce * w1;
      p1.vel.y -= ny * 2.0 * bounce * w1;
      p2.vel.x += nx * 2.0 * bounce * w2;
      p2.vel.y += ny * 2.0 * bounce * w2;
    }
  }
}

void collideCross(ParticleA a, ParticleB b, boolean applyImpulse) {
  float dx = b.pos.x - a.pos.x;
  float dy = b.pos.y - a.pos.y;
  float d  = sqrt(dx*dx + dy*dy);
  float min = a.radius + b.radius;
  if (d < min && d > 0.01) {
    float overlap = min - d;
    float nx = dx / d, ny = dy / d;

    float invMA = 1.0 / a.collisionMass();
    float invMB = 1.0 / b.collisionMass();
    float sumInv = invMA + invMB;
    float wA = invMA / sumInv;
    float wB = invMB / sumInv;

    switch(interactionMode) {
      case 1: // ELASTICA
        a.pos.x -= nx * overlap * wA;
        a.pos.y -= ny * overlap * wA;
        b.pos.x += nx * overlap * wB;
        b.pos.y += ny * overlap * wB;
        if (applyImpulse) {
          float bo = 0.7;
          a.vel.x -= nx * 2.0 * bo * wA;
          a.vel.y -= ny * 2.0 * bo * wA;
          b.vel.x += nx * 2.0 * bo * wB;
          b.vel.y += ny * 2.0 * bo * wB;
        }
        break;
      case 2: // ANELASTICA — energia assorbita
        a.pos.x -= nx * overlap * 0.8 * wA;
        a.pos.y -= ny * overlap * 0.8 * wA;
        b.pos.x += nx * overlap * 0.8 * wB;
        b.pos.y += ny * overlap * 0.8 * wB;
        if (applyImpulse) {
          a.vel.mult(0.6);
          b.vel.mult(0.6);
        }
        break;
      case 3: // SCAMBIO — contaminazione cromatica
        a.pos.x -= nx * overlap * wA;
        a.pos.y -= ny * overlap * wA;
        b.pos.x += nx * overlap * wB;
        b.pos.y += ny * overlap * wB;
        if (applyImpulse) {
          float bo3 = 0.4;
          a.vel.x -= nx * 2.0 * bo3 * wA;
          a.vel.y -= ny * 2.0 * bo3 * wA;
          b.vel.x += nx * 2.0 * bo3 * wB;
          b.vel.y += ny * 2.0 * bo3 * wB;
          if (!preserveIdentity) {
            a.contaminate(b.baseColor, 0.04);
            b.contaminate(a.baseColor, 0.04);
          }
        }
        break;
      case 4: // REPULSIVA forte (separazione doppia rispetto all'overlap)
        a.pos.x -= nx * overlap * 2.0 * wA;
        a.pos.y -= ny * overlap * 2.0 * wA;
        b.pos.x += nx * overlap * 2.0 * wB;
        b.pos.y += ny * overlap * 2.0 * wB;
        if (applyImpulse) {
          float bo4 = 1.4;
          a.vel.x -= nx * 2.0 * bo4 * wA;
          a.vel.y -= ny * 2.0 * bo4 * wA;
          b.vel.x += nx * 2.0 * bo4 * wB;
          b.vel.y += ny * 2.0 * bo4 * wB;
        }
        break;
    }
  }
}

// ============================================================
//  ZONE
// ============================================================
void defineZones() {
  zoneAx = width * 0.33;
  zoneBx = width * 0.66;
  zoneContactStart = zoneAx;
  zoneContactEnd   = zoneBx;
}

void drawZones() {
  noStroke();
  fill(220, 80, 80, 8);   rect(0, 0, zoneAx, height);
  fill(80, 160, 220, 8);  rect(zoneBx, 0, width - zoneBx, height);
  fill(255, 255, 255, 10); rect(zoneAx, 0, zoneBx - zoneAx, height);
  stroke(255, 30);
  line(zoneAx, 0, zoneAx, height);
  line(zoneBx, 0, zoneBx, height);
  noStroke();
}

// ============================================================
//  DEBUG OVERLAY
// ============================================================
void drawDebug() {
  fill(0, 160);
  noStroke();
  rect(0, 0, 340, 238);
  fill(255);
  textSize(12);
  textAlign(LEFT, TOP);
  // k istantanei degli attrattori (stessa formula di applyAttractor)
  float kA = 0.06 - ampLs * 1.5;
  float kB = 0.06 - ampRs * 1.5;
  String signA = kA >= 0 ? "attrae" : "RESPINGE";
  String signB = kB >= 0 ? "attrae" : "RESPINGE";
  // moltiplicatore di massa istantaneo per famiglia (1× parlato, 10× silenzio)
  float massMultA = 1.0 + 9.0 * (1.0 - constrain(ampLs / speakThreshold, 0, 1));
  float massMultB = 1.0 + 9.0 * (1.0 - constrain(ampRs / speakThreshold, 0, 1));
  text("FPS: " + nf(frameRate, 0, 1), 12, 10);
  text("ampL (uomo)  : " + nf(ampLs, 1, 3), 12, 28);
  text("ampR (donna) : " + nf(ampRs, 1, 3), 12, 44);
  text("attr.uomo  k = " + nf(kA, 1, 3) + "  " + signA, 12, 60);
  text("attr.donna k = " + nf(kB, 1, 3) + "  " + signB, 12, 76);
  text("massa uomo  ×" + nf(massMultA, 1, 1)
       + "   massa donna ×" + nf(massMultB, 1, 1), 12, 92);
  text("stato dramma : " + dramaState, 12, 108);
  text("modalità int.: " + modeLabel(interactionMode), 12, 124);
  text("identità     : " + (preserveIdentity ? "PERSISTE" : "CONTAMINA"), 12, 140);
  text("attrattori   : " + (attractorsMobile ? "MOBILI" : "STATICI"), 12, 156);
  text("part/famiglia: " + particlesPerFamily, 12, 172);
  text("audio        : " + (audioLoaded ? "FILE" : "TASTIERA (A/L)"), 12, 188);
  text("onde attive  : A=" + wavesA.size() + "  B=" + wavesB.size()
       + "   turb=" + nf(turbStrength, 1, 3), 12, 204);

  // VU meters
  int meterX = width - 60, meterY = 20, meterW = 18, meterH = 200;
  noFill(); stroke(255, 100);
  rect(meterX,           meterY, meterW, meterH);
  rect(meterX + meterW+8, meterY, meterW, meterH);
  noStroke();
  fill(220, 80, 80);
  float hL = constrain(ampLs * 8, 0, 1) * meterH;
  rect(meterX, meterY + meterH - hL, meterW, hL);
  fill(80, 160, 220);
  float hR = constrain(ampRs * 8, 0, 1) * meterH;
  rect(meterX + meterW+8, meterY + meterH - hR, meterW, hR);
  fill(255); textAlign(CENTER, TOP);
  text("U", meterX + meterW/2, meterY + meterH + 4);
  text("D", meterX + meterW+8 + meterW/2, meterY + meterH + 4);
}

String modeLabel(int m) {
  switch(m) {
    case 1: return "1 ELASTICA";
    case 2: return "2 ANELASTICA (def)";
    case 3: return "3 SCAMBIO";
    case 4: return "4 REPULSIVA";
  }
  return "?";
}

// ============================================================
//  INIT / RESET
// ============================================================
void initParticles() {
  familyA = new ArrayList<ParticleA>();
  familyB = new ArrayList<ParticleB>();
  for (int i = 0; i < particlesPerFamily; i++) {
    familyA.add(new ParticleA(
      random(width * 0.05, width * 0.45),
      random(height * 0.15, height * 0.85)));
    familyB.add(new ParticleB(
      random(width * 0.55, width * 0.95),
      random(height * 0.15, height * 0.85)));
  }
}

// ============================================================
//  INPUT
// ============================================================
HashSet<Character> keysPressed = new HashSet<Character>();

void keyPressed() {
  keysPressed.add(key);
  if (key == ' ') {
    if (audioLoaded) {
      if (player.isPlaying()) player.pause();
      else player.play();
    }
  }
  if (key == 'r' || key == 'R') { initParticles(); wavesA.clear(); wavesB.clear(); }
  if (key >= '1' && key <= '4') interactionMode = key - '0';
  if (key == 'i' || key == 'I') preserveIdentity = !preserveIdentity;
  if (key == 'z' || key == 'Z') showZones = !showZones;
  if (key == 'd' || key == 'D') showDebug = !showDebug;
  if (key == '+' || key == '=') { particlesPerFamily = min(particlesPerFamily + 5, 200); initParticles(); }
  if (key == '-' || key == '_') { particlesPerFamily = max(particlesPerFamily - 5, 5); initParticles(); }
  if (key == 's' || key == 'S') attractorsMobile = false;
  if (key == 'm' || key == 'M') attractorsMobile = true;
  if (key == 'l' || key == 'L') {
    loopAudio = !loopAudio;
    if (audioLoaded) {
      player.pause();
      player.rewind();
      if (loopAudio) player.loop(); else player.play();
    }
  }
}

void keyReleased() {
  keysPressed.remove(key);
}

void dispose() {
  if (audioLoaded && player != null) player.close();
  if (minim != null) minim.stop();
  super.dispose();
}
