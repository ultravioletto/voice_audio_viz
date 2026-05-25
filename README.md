# voice_audio_viz

Prototipo Processing 2D di un sistema particellare audio-reattivo per la
visualizzazione astratta di un dialogo uomo / donna.
Lo scopo non è il rendering finale ma **validare la drammaturgia** prima di
portare il sistema su un engine pesante (Niagara / Unreal).

Due famiglie di particelle (A = uomo, B = donna) si muovono in uno spazio
2D condiviso, ciascuna attirata da un proprio attrattore (quadrato per A,
cerchio per B). L'audio stereo del file in `data/` pilota le forze: il
canale L guida la famiglia A, il canale R la famiglia B.

## Requisiti

- **Processing 4.x** — https://processing.org/download
- Libreria **Minim** — `Tools → Manage Libraries…` → cerca *Minim* →
  Install.

## Setup

1. Clona o scarica il repo. La cartella dello sketch è `voice_audio_viz/`.
2. Apri `voice_audio_viz.pde` in Processing — gli altri `.pde`
   (`Particle`, `ParticleA`, `ParticleB`, `Attractor`, `Wave`) si caricano
   automaticamente come tab.
3. Metti un file audio **stereo** (L = voce uomo, R = voce donna) dentro
   `voice_audio_viz/data/`. Il file di default si chiama
   `Sequence 01.mp3` — il nome è modificabile in cima a
   `voice_audio_viz.pde` (variabile `audioFileName`).
   - Senza file: lo sketch parte comunque e simula l'audio da tastiera
     (tieni premuto `A` per la voce uomo, `L` per la voce donna).
4. Run.

## Risoluzione

Lo sketch parte a **1920 × 1080**, renderer JAVA2D (più compatibile di
P2D per il render offline). Si può cambiare in `settings()` in
`voice_audio_viz.pde`.

## Controlli da tastiera

| Tasto | Funzione |
|------|---------|
| `SPACE` | pausa / riprendi audio |
| `R` | reset particelle + reset onde |
| `1` | modalità collisione ELASTICA |
| `2` | modalità collisione ANELASTICA (default) |
| `3` | modalità collisione SCAMBIO (contaminazione cromatica) |
| `4` | modalità collisione REPULSIVA |
| `I` | toggle identità persistente ↔ contaminazione progressiva |
| `Z` | mostra / nascondi le tre zone (uomo / contatto / donna) |
| `D` | overlay debug (ampiezze, k attrattori, stato, FPS, …) |
| `+` / `-` | aumenta / diminuisci particelle per famiglia |
| `S` / `M` | attrattori statici / mobili (drift Perlin) |
| `L` | loop audio on/off |
| `A` (held) | (solo fallback senza file) simula voce uomo |
| `L` (held) | (solo fallback senza file) simula voce donna |

## Drammaturgia: le regole fissate

Queste sono decisioni dramaturgiche fatte in iterazione e implementate nel
codice. Tutte sono visibili / modificabili in `voice_audio_viz.pde`,
`ParticleA/B.pde`, `Attractor.pde`.

- **Attrattori family-private**: il quadrato agisce solo su A, il cerchio
  solo su B. Niente cross-family a distanza.
- **Silenzio attrae, parlato respinge**: la forza dell'attrattore della
  propria famiglia cambia segno con l'ampiezza della propria voce.
  Implementato come `k = 0.06 - amp * 1.8` in
  `ParticleA/B.applyAttractor`.
- **Le due famiglie si parlano solo per collisione**: nessuna forza a
  distanza fra A e B. Quando si toccano, la modalità (tasti `1`..`4`)
  decide cosa succede.
- **Corpi rigidi**: ParticleA è un quadrato pieno che ruota, ParticleB un
  cerchio pieno. Niente soft-body.
- **Massa dinamica nelle collisioni (10×)**: chi tace è "ancorato"
  (massa = 10× area), chi parla è leggero. Solo le collisioni risentono
  della massa.
- **Attrattori come ostacoli fisici**: entrambi gli attrattori collidono
  con tutte le particelle di entrambe le famiglie. Massa infinita.
- **Risoluzione iterativa delle collisioni** (4 passate per frame): la
  prima applica impulso, le altre tre solo separazione di posizione.
  Evita cluster ammucchiati.

## Effetti ambientali

Due livelli sopra la fisica base:

- **Turbulence field globale**: tutte le particelle subiscono una spinta
  ambiente Perlin (flow field). Indipendente dall'audio. Parametri
  `turbStrength`, `turbScale`, `turbTimeScale` in cima al main.
- **Onde concentriche all'onset**: ogni volta che un canale audio passa da
  silenzio a parlato, parte un cerchio dall'attrattore corrispondente.
  L'onda dipinge di bianco le particelle della propria famiglia che
  attraversa, poi il bianco sfuma verso il colore di base (decay in
  `WHITE_DECAY`). Una sola onda per onset (non continua).

## Colori

Cinque slot in cima a `voice_audio_viz.pde`:

```java
color bgCol   = color(12, 12, 16);
color colAmin = color(0,   0,   0);
color colAmax = color(220, 80,  80);
color colBmin = color(0,   0,   0);
color colBmax = color(80,  160, 220);
```

- `bgCol` — background dello sketch.
- `colXmin` / `colXmax` — range cromatico della famiglia X. Ogni
  particella pesca un punto random sul lerp `[colXmin..colXmax]` al
  construct. Il fill dell'attrattore X va da `colXmin` (silenzio) a
  `colXmax` (picco) con lo stesso mapping dei VU meter di debug.

## Modalità render offline (export video sync audio)

Per esportare frame in sync sample-accurate con l'audio (poi compositing
in Premiere / DaVinci / FFmpeg):

1. In cima a `voice_audio_viz.pde` setta `boolean offlineRender = true;`.
2. Verifica che `audioFileName` punti al file in `data/`.
3. Run.
4. Lo sketch carica l'audio come buffer raw, gira il più veloce possibile
   (il `frameRate(60)` non viene rispettato in render), e salva PNG
   numerati in `voice_audio_viz/frames/####.png`. A fine audio esce
   automaticamente.
5. Riporta `offlineRender = false` per tornare al modo live.

I seed (`randomSeed(42)`, `noiseSeed(42)`) sono fissi: lo stesso codice
+ stesso file audio danno sempre lo stesso video.

Composizione in Premiere: importa la sequenza PNG a 60fps + la traccia
audio originale separatamente; allineate al frame 0 sono in sync
automaticamente.

In alternativa, da terminale:

```bash
ffmpeg -framerate 60 -i frames/%04d.png -i "data/Sequence 01.mp3" \
       -c:v libx264 -pix_fmt yuv420p -crf 16 \
       -c:a aac -b:a 192k -shortest output.mp4
```

## Toolchain

Prototipo Processing 2D → quando la drammaturgia è validata, le scelte
(modalità di collisione, colori, parametri di forza, regole audio) si
portano su Niagara/Unreal per la versione finale dell'installazione.

## Licenza

MIT — vedi [LICENSE](LICENSE).
