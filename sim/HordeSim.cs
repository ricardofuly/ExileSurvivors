using Godot;
using System;
using System.Collections.Generic;
using System.Diagnostics;

/// <summary>
/// Simulação da horda (GDD §16.2): inimigos NÃO são nós. Structure-of-Arrays + spatial hash +
/// flow field + MultiMesh. Também simula projéteis e coletáveis (XP/loot) pelos mesmos princípios.
/// O GDScript conversa por chamadas grossas (Step, Hit*, Fire*, Take*), nunca por inimigo.
/// </summary>
public partial class HordeSim : Node3D
{
    // ------------------------------------------------------------------ limites
    public const int MaxEnemies = 6000;
    public const int MaxProj = 3000;
    public const int MaxPickups = 5000;
    public const int MaxDying = 600;
    const int HandleMul = 8192;
    const int MaxTypes = 16;

    // flags
    public const int F_VELOZ = 1, F_ESCUDADO = 2, F_EXPLOSIVO = 4, F_INVOCADOR = 8, F_TELEPORTE = 16,
        F_AURA = 32, F_RASTRO = 64, F_REFLEXO = 128, F_REGEN = 256, F_TEMPESTADE = 512,
        F_PROTECTED = 4096, F_ELITE = 8192, F_NODROP = 16384;

    // eventos (stride 6): kind, a, b, c, d, e
    public const int EV_DEATH = 1, EV_PLAYER_HIT = 2, EV_TELEGRAPH = 3, EV_RING = 4, EV_HEAL = 5, EV_PROJ_HIT = 6;
    /// <summary>Acertos de projétil (sem explosão) avisados por passo: só para o efeito visual de impacto.</summary>
    const int MaxProjHitEv = 14;
    int projHitEv;

    // ------------------------------------------------------------------ tipos
    readonly float[] tRadius = new float[MaxTypes], tHeight = new float[MaxTypes], tSpeed = new float[MaxTypes],
        tHp = new float[MaxTypes], tDmg = new float[MaxTypes];
    readonly int[] tBehavior = new int[MaxTypes];
    readonly Color[] tColor = new Color[MaxTypes];

    // ------------------------------------------------------------------ inimigos (SoA)
    readonly float[] px = new float[MaxEnemies], pz = new float[MaxEnemies], kx = new float[MaxEnemies], kz = new float[MaxEnemies];
    readonly float[] hp = new float[MaxEnemies], maxHp = new float[MaxEnemies], dmg = new float[MaxEnemies], spd = new float[MaxEnemies];
    readonly float[] rad = new float[MaxEnemies], hgt = new float[MaxEnemies], atkCd = new float[MaxEnemies], timer = new float[MaxEnemies];
    readonly float[] shield = new float[MaxEnemies], shieldCd = new float[MaxEnemies], auxT = new float[MaxEnemies];
    readonly float[] burnDps = new float[MaxEnemies], burnT = new float[MaxEnemies], chillT = new float[MaxEnemies], freezeT = new float[MaxEnemies], freezeAcc = new float[MaxEnemies];
    readonly float[] shockT = new float[MaxEnemies], shockAmp = new float[MaxEnemies], bleedDps = new float[MaxEnemies], bleedT = new float[MaxEnemies];
    readonly float[] markT = new float[MaxEnemies], markAmp = new float[MaxEnemies], flash = new float[MaxEnemies], spawnT = new float[MaxEnemies];
    readonly float[] poisonDps = new float[MaxEnemies], poisonT = new float[MaxEnemies];
    readonly byte[] prolifF = new byte[MaxEnemies];
    int critCount;
    // isca (Golem): inimigos dentro do raio perseguem a isca em vez do jogador
    bool decoyOn; float decoyX, decoyZ, decoyR;
    readonly float[] dirX = new float[MaxEnemies], dirZ = new float[MaxEnemies], tgtX = new float[MaxEnemies], tgtZ = new float[MaxEnemies];
    readonly float[] faceX = new float[MaxEnemies], faceZ = new float[MaxEnemies], animPh = new float[MaxEnemies];
    readonly byte[] etype = new byte[MaxEnemies], state = new byte[MaxEnemies], beh = new byte[MaxEnemies];
    readonly bool[] alive = new bool[MaxEnemies], hasTgt = new bool[MaxEnemies], moved = new bool[MaxEnemies];
    readonly int[] flags = new int[MaxEnemies], gen = new int[MaxEnemies], slotOf = new int[MaxEnemies], dotSlot = new int[MaxEnemies];
    readonly int[] aliveIdx = new int[MaxEnemies];
    readonly int[] freeStack = new int[MaxEnemies];
    int aliveCount, freeTop;

    // morrendo (anima encolhendo)
    readonly float[] dyX = new float[MaxDying], dyZ = new float[MaxDying], dyR = new float[MaxDying], dyH = new float[MaxDying], dyT = new float[MaxDying];
    readonly Color[] dyC = new Color[MaxDying];
    readonly float[] dyFx = new float[MaxDying], dyFz = new float[MaxDying], dyPh = new float[MaxDying];
    readonly byte[] dyType = new byte[MaxDying];
    int dyCount;

    // ------------------------------------------------------------------ hit spec
    struct HitSpec
    {
        public float Dmg, CritChance, CritMult, AilMul, Knock, Leech, DeathExplode;
        public int Type, Slot;
        public bool Chill;
        public float Bleed, Poison, Wither, Curse, ExecuteT, DotMulS;
        public bool Prolif;
    }
    HitSpec cur;

    // ------------------------------------------------------------------ projéteis
    readonly float[] jx = new float[MaxProj], jz = new float[MaxProj], jdx = new float[MaxProj], jdz = new float[MaxProj];
    readonly float[] jSpeed = new float[MaxProj], jLife = new float[MaxProj], jRad = new float[MaxProj], jExplode = new float[MaxProj];
    readonly int[] jPierce = new int[MaxProj], jChain = new int[MaxProj], jFork = new int[MaxProj], jShards = new int[MaxProj];
    readonly int[] jRet = new int[MaxProj], jRico = new int[MaxProj];
    readonly int[] jH0 = new int[MaxProj], jH1 = new int[MaxProj], jH2 = new int[MaxProj], jH3 = new int[MaxProj];
    readonly bool[] jHostile = new bool[MaxProj];
    readonly HitSpec[] jSpec = new HitSpec[MaxProj];
    int projCount;

    // ------------------------------------------------------------------ coletáveis
    readonly float[] cx = new float[MaxPickups], cz = new float[MaxPickups], cVal = new float[MaxPickups], cAge = new float[MaxPickups], cSize = new float[MaxPickups];
    readonly byte[] cKind = new byte[MaxPickups];
    readonly bool[] cFly = new bool[MaxPickups], cBeam = new bool[MaxPickups];
    readonly Color[] cCol = new Color[MaxPickups];
    int pickCount;
    float overflowXp;

    // ------------------------------------------------------------------ mundo
    float half = 48f;
    int gw = 48; float gcell = 2f; byte[] blocked = new byte[48 * 48];
    int[] fdist; float[] flowX, flowZ; bool[] los; int lastPlayerCell = -1; float flowTimer;
    int[] bfsQueue;
    // spatial hash
    const float HCell = 1.5f;
    int hw; int[] hStart, hItems, hCount;
    float plx, plz;
    double time;
    readonly Random rng = new Random(12345);

    // ------------------------------------------------------------------ parâmetros públicos
    public float PlayerRadius = 0.5f;
    public float MagnetRadius = 3.0f;
    public float EnemySpeedMul = 1.0f;
    public float ArenaRadius = 9999f;
    public float ExecuteThreshold = 0f;
    public float ShockMul = 1f;
    public float AilChanceMul = 1f;
    public float DotMul = 1f;
    public float SpawnHpMul = 1f, SpawnDmgMul = 1f;
    public int MaxAlive = 4000;
    public Color Tint = new Color(1, 1, 1);
    public bool Frozen = false;   // pausa a IA (boneco de treino / debug)

    // estatísticas
    public int Kills;
    public double LastStepMs;
    readonly double[] skillDamage = new double[16];
    float leechAcc;

    // saídas
    readonly List<float> events = new List<float>(1024);
    readonly List<float> collected = new List<float>(256);
    // números de dano agregados (grade 3 m)
    const int NumW = 40; const float NumCell = 3f;
    readonly float[] numSum = new float[NumW * NumW], numX = new float[NumW * NumW], numZ = new float[NumW * NumW];
    readonly int[] numN = new int[NumW * NumW], numFlags = new int[NumW * NumW];
    // explosões pendentes (gatilho em morte)
    struct PendingBoom { public float X, Z, R; public HitSpec Spec; }
    readonly List<PendingBoom> booms = new List<PendingBoom>(64);

    // render
    MultiMesh mmProj, mmPick, mmBeam;
    float[] bufProj = new float[0], bufPick = new float[0], bufBeam = new float[0];
    // um MultiMesh por tipo de inimigo (GDD §16.2); com modelo assado (VAT) ou cilindro
    readonly MultiMesh[] mmType = new MultiMesh[MaxTypes];
    readonly float[][] bufType = new float[MaxTypes][];
    readonly int[] cntType = new int[MaxTypes], offType = new int[MaxTypes];
    readonly bool[] tModel = new bool[MaxTypes];
    readonly float[] tModelScale = new float[MaxTypes], tAnimRate = new float[MaxTypes];
    Mesh cylMesh;
    const int EStride = 20;

    // ================================================================== grama interativa
    // Mapa de interação da grama (256² cobrindo a arena, 0,375 m/texel), lido pelo shader de grama e de chão:
    //   R,G = para onde a grama deita (vetor no plano)   B = tinta (>0,5 queimada, <0,5 congelada)   A = amassada
    // Jogador, inimigos, projéteis e toda área de dano carimbam o mapa; ele se recupera sozinho com o tempo.
    const int GRes = 256;
    const float GTexel = 96f / GRes;
    float[] gBx, gBz, gTint, gFlat;
    byte[] gBytes;
    Image gImage; ImageTexture gTex;
    bool grassOn; int gFrame;

    /// <summary>Liga o mapa de interação e devolve a textura para os materiais.</summary>
    public ImageTexture EnableGrass()
    {
        int n = GRes * GRes;
        gBx = new float[n]; gBz = new float[n]; gTint = new float[n]; gFlat = new float[n];
        gBytes = new byte[n * 4];
        for (int i = 0; i < n; i++) { gBytes[i * 4] = 128; gBytes[i * 4 + 1] = 128; gBytes[i * 4 + 2] = 128; }
        gImage = Image.CreateFromData(GRes, GRes, false, Image.Format.Rgba8, gBytes);
        gTex = ImageTexture.CreateFromImage(gImage);
        grassOn = true;
        return gTex;
    }

    /// <summary>mode: 0 empurra para fora, 1 empurra na direção (dirX, dirZ), 2 gira (redemoinho).
    /// blend = quanto o carimbo substitui o estado atual (1 = impulso, &lt;1 = contínuo).</summary>
    void GStamp(float x, float z, float r, float push, float flat, float tint, float dirX2, float dirZ2, int mode, float blend)
    {
        if (!grassOn || r <= 0.01f) return;
        int x0 = (int)((x - r + 48f) / GTexel), x1 = (int)((x + r + 48f) / GTexel);
        int z0 = (int)((z - r + 48f) / GTexel), z1 = (int)((z + r + 48f) / GTexel);
        if (x0 < 0) x0 = 0; if (z0 < 0) z0 = 0; if (x1 >= GRes) x1 = GRes - 1; if (z1 >= GRes) z1 = GRes - 1;
        float inv = 1f / r, r2 = r * r;
        for (int tz = z0; tz <= z1; tz++)
        {
            float wz = (tz + 0.5f) * GTexel - 48f - z;
            int row = tz * GRes;
            for (int tx = x0; tx <= x1; tx++)
            {
                float wx = (tx + 0.5f) * GTexel - 48f - x;
                float d2 = wx * wx + wz * wz;
                if (d2 > r2) continue;
                float d = MathF.Sqrt(d2);
                float w = 1f - d * inv; w = w * (2f - w);
                int i = row + tx;
                if (push > 0f)
                {
                    float ux, uz;
                    if (mode == 1) { ux = dirX2; uz = dirZ2; }
                    else
                    {
                        float il = d > 0.001f ? 1f / d : 0f;
                        ux = wx * il; uz = wz * il;
                        if (mode == 2) { float t2 = ux; ux = -uz * 0.85f + ux * 0.25f; uz = t2 * 0.85f + uz * 0.25f; }
                    }
                    float k = w * blend;
                    gBx[i] += (ux * push - gBx[i]) * k;
                    gBz[i] += (uz * push - gBz[i]) * k;
                }
                if (flat > 0f) { float f = flat * w; if (f > gFlat[i]) gFlat[i] = f; }
                if (tint > 0f) { float t3 = tint * w; if (t3 > gTint[i]) gTint[i] = t3; }
                else if (tint < 0f) { float t3 = tint * w; if (t3 < gTint[i]) gTint[i] = t3; }
            }
        }
    }

    static float TintOf(int dtype) => dtype == 1 ? 0.95f : dtype == 2 ? -0.95f : dtype == 3 ? 0.3f : dtype == 4 ? 0.2f : 0f;

    /// <summary>Explosão/impacto: empurra a grama para fora e queima/congela conforme o tipo de dano.</summary>
    public void GrassBlast(float x, float z, float r, int dtype) { GStamp(x, z, r * 1.15f, 1f, 0.6f, TintOf(dtype), 0, 0, 0, 1f); }
    /// <summary>Amassa a grama (telegrafias no chão ficam visíveis).</summary>
    public void GrassFlatten(float x, float z, float r, float amount) { GStamp(x, z, r, 0f, amount, 0f, 0, 0, 0, 1f); }
    public void GrassSwirl(float x, float z, float r, float strength) { GStamp(x, z, r, strength, 0.35f, 0f, 0, 0, 2, 0.8f); }
    public void GrassPushDir(float x, float z, float r, float dx, float dz, float strength) { GStamp(x, z, r, strength, 0.3f, 0f, dx, dz, 1, 0.9f); }

    float gAcc;
    void StepGrass(float dt)
    {
        if (!grassOn) return;
        gFrame++;
        gAcc += dt;
        // jogador e inimigos pisam a grama (metade dos inimigos por quadro)
        GStamp(plx, plz, 1.15f, 0.95f, 0.55f, 0f, 0, 0, 0, 0.6f);
        for (int a = gFrame & 1; a < aliveCount; a += 2)
        {
            int i = aliveIdx[a];
            GStamp(px[i], pz[i], rad[i] + 0.32f, 0.6f, 0.5f, 0f, 0, 0, 0, 0.7f);
        }
        for (int j = 0; j < projCount; j++)
            GStamp(jx[j], jz[j], jRad[j] + 0.45f, 0.7f, 0.2f, jHostile[j] ? 0f : TintOf(jSpec[j].Type) * 0.35f, jdx[j], jdz[j], 1, 0.7f);
        if ((gFrame & 1) != 0) return;
        // recuperação + empacotamento num passo só, a cada dois quadros
        float kb = MathF.Exp(-gAcc * 2.4f), kf = MathF.Exp(-gAcc * 1.5f), ks = MathF.Exp(-gAcc * 0.16f), kc = MathF.Exp(-gAcc * 0.45f);
        gAcc = 0f;
        int n = GRes * GRes;
        unsafe
        {
            fixed (float* pbx = gBx, pbz = gBz, pt = gTint, pf = gFlat)
            fixed (byte* pb = gBytes)
            {
                byte* o = pb;
                for (int i = 0; i < n; i++, o += 4)
                {
                    float bx = pbx[i] * kb, bz = pbz[i] * kb, f = pf[i] * kf, t = pt[i];
                    t = t > 0f ? t * ks : t * kc;
                    pbx[i] = bx; pbz[i] = bz; pf[i] = f; pt[i] = t;
                    int ibx = (int)(bx * 127f + 128f), ibz = (int)(bz * 127f + 128f), it = (int)(t * 127f + 128f), ifl = (int)(f * 255f);
                    o[0] = (byte)(ibx < 0 ? 0 : ibx > 255 ? 255 : ibx);
                    o[1] = (byte)(ibz < 0 ? 0 : ibz > 255 ? 255 : ibz);
                    o[2] = (byte)(it < 0 ? 0 : it > 255 ? 255 : it);
                    o[3] = (byte)(ifl > 255 ? 255 : ifl);
                }
            }
        }
        gImage.SetData(GRes, GRes, false, Image.Format.Rgba8, gBytes);
        gTex.Update(gImage);
    }

    // ================================================================== setup
    public override void _Ready()
    {
        for (int i = MaxEnemies - 1; i >= 0; i--) freeStack[freeTop++] = i;
        hw = (int)MathF.Ceiling(2f * 64f / HCell) + 2;
        hStart = new int[hw * hw + 1]; hCount = new int[hw * hw]; hItems = new int[MaxEnemies];
        BuildRender();
    }

    void BuildRender()
    {
        var cyl = new CylinderMesh { TopRadius = 0.42f, BottomRadius = 0.5f, Height = 1f, RadialSegments = 10, Rings = 1 };
        var mat = new StandardMaterial3D { VertexColorUseAsAlbedo = true, Roughness = 0.85f };
        cyl.Material = mat;
        cylMesh = cyl;

        var sph = new SphereMesh { Radius = 0.5f, Height = 1f, RadialSegments = 8, Rings = 4 };
        var matU = new StandardMaterial3D { VertexColorUseAsAlbedo = true, ShadingMode = BaseMaterial3D.ShadingModeEnum.Unshaded };
        sph.Material = matU;
        mmProj = MakeMM(sph, false, false);

        var gem = new BoxMesh { Size = new Vector3(1, 1, 1) };
        gem.Material = matU;
        mmPick = MakeMM(gem, false, false);

        var beam = new BoxMesh { Size = new Vector3(0.14f, 7f, 0.14f) };
        var matB = new StandardMaterial3D
        {
            VertexColorUseAsAlbedo = true, ShadingMode = BaseMaterial3D.ShadingModeEnum.Unshaded,
            Transparency = BaseMaterial3D.TransparencyEnum.Alpha, BlendMode = BaseMaterial3D.BlendModeEnum.Add
        };
        beam.Material = matB;
        mmBeam = MakeMM(beam, false, false);
    }

    MultiMesh MakeMM(Mesh mesh, bool shadows, bool custom)
    {
        var mm = new MultiMesh { TransformFormat = MultiMesh.TransformFormatEnum.Transform3D, UseColors = true, UseCustomData = custom, Mesh = mesh, InstanceCount = 0 };
        mm.CustomAabb = new Aabb(new Vector3(-80, -2, -80), new Vector3(160, 14, 160));
        var mi = new MultiMeshInstance3D { Multimesh = mm };
        mi.CastShadow = shadows ? GeometryInstance3D.ShadowCastingSetting.On : GeometryInstance3D.ShadowCastingSetting.Off;
        AddChild(mi);
        return mm;
    }

    /// <summary>Define a arena: meia-largura, grade caminhável (1 = bloqueado) e tamanho da célula.</summary>
    public void Setup(float arenaHalf, int gridW, byte[] blockedGrid, float cellSize)
    {
        half = arenaHalf; gw = gridW; gcell = cellSize; blocked = blockedGrid;
        fdist = new int[gw * gw]; flowX = new float[gw * gw]; flowZ = new float[gw * gw]; los = new bool[gw * gw];
        bfsQueue = new int[gw * gw];
        lastPlayerCell = -1;
    }

    /// <summary>Troca o cilindro de um tipo por um modelo assado (malha de altura 1 + material VAT).
    /// modelScale multiplica a altura do inimigo; animRate = ciclos de animação por segundo andando.</summary>
    public void SetTypeModel(int idx, Mesh mesh, Material material, float modelScale, float animRate)
    {
        if (mmType[idx] != null) { mmType[idx].Mesh = mesh; }
        else mmType[idx] = MakeMM(mesh, true, true);
        foreach (var c in GetChildren())
            if (c is MultiMeshInstance3D m && m.Multimesh == mmType[idx]) m.MaterialOverride = material;
        tModel[idx] = true; tModelScale[idx] = modelScale; tAnimRate[idx] = animRate;
    }

    MultiMesh TypeMM(int t)
    {
        if (mmType[t] == null) mmType[t] = MakeMM(cylMesh, true, true);
        return mmType[t];
    }

    public void SetBlocked(byte[] blockedGrid) { blocked = blockedGrid; lastPlayerCell = -1; }

    public void DefineType(int idx, int behavior, float radius, float height, float speed, float baseHp, float baseDmg, Color color)
    {
        tBehavior[idx] = behavior; tRadius[idx] = radius; tHeight[idx] = height; tSpeed[idx] = speed;
        tHp[idx] = baseHp; tDmg[idx] = baseDmg; tColor[idx] = color;
    }

    // setters explícitos (a fronteira GDScript ↔ C# usa só métodos)
    public void SetMagnet(float r) { MagnetRadius = r; }
    public void SetEnemySpeedMul(float m) { EnemySpeedMul = m; }
    public void SetArenaRadius(float r) { ArenaRadius = r; }
    public void SetCombatParams(float executeThreshold, float shockMul, float ailChanceMul, float dotMul)
    { ExecuteThreshold = executeThreshold; ShockMul = shockMul; AilChanceMul = ailChanceMul; DotMul = dotMul; }
    public void SetSpawnScaling(float hpMul, float dmgMul) { SpawnHpMul = hpMul; SpawnDmgMul = dmgMul; }
    public void SetMaxAlive(int n) { MaxAlive = Math.Min(n, MaxEnemies - 50); }
    public void SetTint(Color c) { Tint = c; }
    public void SetFrozen(bool f) { Frozen = f; }
    public int GetKills() => Kills;
    public double GetLastStepMs() => LastStepMs;

    // ================================================================== util
    float Rand() => (float)rng.NextDouble();
    int Handle(int i) => gen[i] * HandleMul + i;
    int Resolve(int h)
    {
        if (h < 0) return -1;
        int i = h % HandleMul;
        if (i >= MaxEnemies || !alive[i] || gen[i] != h / HandleMul) return -1;
        return i;
    }
    bool BlockedAt(float x, float z)
    {
        int cxi = (int)((x + half) / gcell), czi = (int)((z + half) / gcell);
        if (cxi < 0 || czi < 0 || cxi >= gw || czi >= gw) return true;
        return blocked[czi * gw + cxi] != 0;
    }
    int HCellOf(float x, float z)
    {
        int ix = (int)((x + 64f) / HCell), iz = (int)((z + 64f) / HCell);
        if (ix < 0) ix = 0; else if (ix >= hw) ix = hw - 1;
        if (iz < 0) iz = 0; else if (iz >= hw) iz = hw - 1;
        return iz * hw + ix;
    }
    void Ev(int kind, float a, float b, float c, float d, float e)
    {
        if (events.Count > 6 * 4000) return;
        events.Add(kind); events.Add(a); events.Add(b); events.Add(c); events.Add(d); events.Add(e);
    }

    // ================================================================== spawn / kill
    public int Spawn(int type, float x, float z, float hpMul, float dmgMul, float spdMul, int fl, float scale)
    {
        if (freeTop == 0 || aliveCount >= MaxEnemies) return -1;
        int i = freeStack[--freeTop];
        alive[i] = true; gen[i] = (gen[i] + 1) % 200000;
        slotOf[i] = aliveCount; aliveIdx[aliveCount++] = i;
        etype[i] = (byte)type; beh[i] = (byte)tBehavior[type]; state[i] = 0; flags[i] = fl;
        px[i] = x; pz[i] = z; kx[i] = 0; kz[i] = 0;
        maxHp[i] = tHp[type] * hpMul; hp[i] = maxHp[i]; dmg[i] = tDmg[type] * dmgMul; spd[i] = tSpeed[type] * spdMul;
        rad[i] = tRadius[type] * scale; hgt[i] = tHeight[type] * scale;
        atkCd[i] = 0.3f + Rand() * 0.4f; timer[i] = 1.5f + Rand() * 2.5f; auxT[i] = 0;
        shield[i] = (fl & F_ESCUDADO) != 0 ? maxHp[i] * 0.3f : 0; shieldCd[i] = 0;
        burnDps[i] = 0; burnT[i] = 0; chillT[i] = 0; freezeT[i] = 0; freezeAcc[i] = 0; shockT[i] = 0; shockAmp[i] = 0;
        bleedDps[i] = 0; bleedT[i] = 0; markT[i] = 0; markAmp[i] = 0; flash[i] = 0; spawnT[i] = 0.35f;
        poisonDps[i] = 0; poisonT[i] = 0; prolifF[i] = 0;
        dirX[i] = 0; dirZ[i] = 1; hasTgt[i] = false; moved[i] = false; dotSlot[i] = 0;
        float fdx = plx - x, fdz = plz - z; float fl2 = MathF.Sqrt(fdx * fdx + fdz * fdz) + 0.001f;
        faceX[i] = fdx / fl2; faceZ[i] = fdz / fl2; animPh[i] = Rand();
        return Handle(i);
    }

    public int SpawnRunner(int type, float x, float z, float dx, float dz, float hpMul, float dmgMul, float lifetime)
    {
        int h = Spawn(type, x, z, hpMul, dmgMul, 1f, F_NODROP, 1f);
        int i = Resolve(h);
        if (i >= 0) { dirX[i] = dx; dirZ[i] = dz; timer[i] = lifetime; }
        return h;
    }

    void Remove(int i)
    {
        int s = slotOf[i]; int last = aliveIdx[--aliveCount];
        aliveIdx[s] = last; slotOf[last] = s;
        alive[i] = false; freeStack[freeTop++] = i;
    }

    void Kill(int i, int slot, bool fromHit)
    {
        if (!alive[i]) return;
        Kills++;
        if (prolifF[i] != 0 && (burnT[i] > 0f || chillT[i] > 0f || shockT[i] > 0f || poisonT[i] > 0f || bleedT[i] > 0f)) Proliferate(i);
        Ev(EV_DEATH, px[i], pz[i], etype[i], flags[i], slot);
        if (dyCount < MaxDying)
        {
            int d = dyCount++;
            dyX[d] = px[i]; dyZ[d] = pz[i]; dyR[d] = rad[i]; dyH[d] = hgt[i]; dyT[d] = 0.18f; dyC[d] = new Color(1, 1, 1);
            dyType[d] = etype[i]; dyFx[d] = faceX[i]; dyFz[d] = faceZ[i]; dyPh[d] = animPh[i];
        }
        Remove(i);
    }

    /// <summary>Espalha os ailments de um inimigo que morreu para até 8 vizinhos a 3 m (suporte Proliferação, Contágio).</summary>
    void Proliferate(int src)
    {
        float x = px[src], z = pz[src]; const float r = 3f; int n = 0;
        int c0x = (int)((x - r + 64f) / HCell), c1x = (int)((x + r + 64f) / HCell);
        int c0z = (int)((z - r + 64f) / HCell), c1z = (int)((z + r + 64f) / HCell);
        if (c0x < 0) c0x = 0; if (c0z < 0) c0z = 0; if (c1x >= hw) c1x = hw - 1; if (c1z >= hw) c1z = hw - 1;
        for (int zz = c0z; zz <= c1z && n < 8; zz++)
            for (int xx = c0x; xx <= c1x && n < 8; xx++)
            {
                int c = zz * hw + xx;
                for (int k = hStart[c], e = hStart[c + 1]; k < e && n < 8; k++)
                {
                    int i = hItems[k];
                    if (!alive[i] || i == src) continue;
                    float ex = px[i] - x, ez = pz[i] - z; if (ex * ex + ez * ez > r * r) continue;
                    if (burnT[src] > 0f) { burnDps[i] = MathF.Max(burnDps[i], burnDps[src] * 0.8f); burnT[i] = MathF.Max(burnT[i], 2f); }
                    if (poisonT[src] > 0f) { poisonDps[i] = MathF.Max(poisonDps[i], poisonDps[src] * 0.8f); poisonT[i] = MathF.Max(poisonT[i], 3f); }
                    if (bleedT[src] > 0f) { bleedDps[i] = MathF.Max(bleedDps[i], bleedDps[src] * 0.8f); bleedT[i] = MathF.Max(bleedT[i], 2f); }
                    if (chillT[src] > 0f) chillT[i] = MathF.Max(chillT[i], 2f);
                    if (shockT[src] > 0f) { shockT[i] = MathF.Max(shockT[i], 2f); shockAmp[i] = MathF.Max(shockAmp[i], shockAmp[src]); }
                    prolifF[i] = 1; dotSlot[i] = dotSlot[src];
                    n++;
                }
            }
        if (n > 0) Ev(EV_RING, x, z, r, burnT[src] > 0f ? 1 : poisonT[src] > 0f ? 4 : 2, 0);
    }

    /// <summary>Remove sem evento de morte (ex.: besta do estouro que saiu da arena).</summary>
    public void Despawn(int handle) { int i = Resolve(handle); if (i >= 0) Remove(i); }

    public void DespawnAll()
    {
        while (aliveCount > 0) Remove(aliveIdx[aliveCount - 1]);
        projCount = 0;
    }

    // ================================================================== dano
    public void SetHit(float damage, int dtype, float critChance, float critMult, float ailMul, float knock, int slot, float leech, float deathExplode, bool chill)
    {
        cur.Dmg = damage; cur.Type = dtype; cur.CritChance = critChance; cur.CritMult = critMult; cur.AilMul = ailMul;
        cur.Knock = knock; cur.Slot = slot; cur.Leech = leech; cur.DeathExplode = deathExplode; cur.Chill = chill;
        cur.Bleed = 0f; cur.Poison = 0f; cur.Wither = 0f; cur.Curse = 0f; cur.ExecuteT = 0f; cur.DotMulS = 1f; cur.Prolif = false;
        nextReturns = 0; nextRico = 0;
    }

    /// <summary>Efeitos de suporte no próximo acerto (chamar depois de SetHit): chance de sangrar/envenenar,
    /// definhar (acumula vulnerabilidade), maldição (vulnerabilidade fixa), execução, proliferação, multiplicador de DoT.</summary>
    public void SetHitExtra(float bleed, float poison, float wither, float curse, float execute, bool prolif, float dotMul)
    {
        cur.Bleed = bleed; cur.Poison = poison; cur.Wither = wither; cur.Curse = curse; cur.ExecuteT = execute; cur.Prolif = prolif; cur.DotMulS = dotMul;
    }

    int nextReturns, nextRico;
    /// <summary>Próximos FireProjectile: quantas vezes o projétil volta ao jogador e quantos ricochetes ele tem.</summary>
    public void SetProjExtra(int returns, int ricochet) { nextReturns = returns; nextRico = ricochet; }

    public int TakeCrits() { int c = critCount; critCount = 0; return c; }

    public void SetDecoy(float x, float z, float r, bool on) { decoyX = x; decoyZ = z; decoyR = r; decoyOn = on; }

    public int CountBurningInCircle(float x, float z, float r)
    {
        int n = 0; float r2 = r * r;
        for (int a = 0; a < aliveCount; a++)
        {
            int i = aliveIdx[a];
            if (burnT[i] <= 0f) continue;
            float ex = px[i] - x, ez = pz[i] - z;
            if (ex * ex + ez * ez <= r2) n++;
        }
        return n;
    }

    void AddNumber(float x, float z, float amount, int type, bool crit)
    {
        int ix = (int)((x + 60f) / NumCell), iz = (int)((z + 60f) / NumCell);
        if (ix < 0 || iz < 0 || ix >= NumW || iz >= NumW) return;
        int c = iz * NumW + ix;
        numSum[c] += amount; numX[c] += x; numZ[c] += z; numN[c]++;
        numFlags[c] = type | (crit ? 8 : (numFlags[c] & 8));
    }

    bool ApplyDamage(int i, ref HitSpec s, float mult)
    {
        if (!alive[i]) return false;
        float d = s.Dmg * mult;
        if (d <= 0f) { if (s.Chill) chillT[i] = 2f; return false; }
        bool crit = s.CritChance > 0f && Rand() < s.CritChance;
        if (crit) { d *= s.CritMult; critCount++; }
        if (shockT[i] > 0f) d *= 1f + shockAmp[i];
        if (markT[i] > 0f) d *= 1f + markAmp[i];
        int fl = flags[i];
        if ((fl & F_PROTECTED) != 0) d *= 0.1f;
        bool big = etype[i] == 7 || (fl & F_ELITE) != 0;
        if (shield[i] > 0f)
        {
            shieldCd[i] = 3f;
            shield[i] -= d;
            if (shield[i] < 0f) { d = -shield[i]; shield[i] = 0f; } else d = 0f;
        }
        if ((fl & F_REFLEXO) != 0 && auxT[i] <= 0f)
        {
            auxT[i] = 0.6f;
            Ev(EV_PLAYER_HIT, dmg[i] * 0.3f, s.Type, px[i], pz[i], 3);
        }
        hp[i] -= d; flash[i] = 0.12f;
        if (s.Slot >= 0 && s.Slot < 16) skillDamage[s.Slot] += d;
        leechAcc += d * s.Leech;
        AddNumber(px[i], pz[i], d, s.Type, crit);
        dotSlot[i] = s.Slot;
        // ailments (GDD §6.4)
        float ail = s.AilMul * AilChanceMul;
        switch (s.Type)
        {
            case 0:
                if (Rand() < 0.15f * ail) { bleedDps[i] = MathF.Max(bleedDps[i], d * 0.3f * DotMul); bleedT[i] = 4f; }
                break;
            case 1:
                if (Rand() < 0.25f * ail) { burnDps[i] = MathF.Max(burnDps[i], d * 0.4f * DotMul); burnT[i] = 3f; }
                break;
            case 2:
                chillT[i] = 2.5f;
                if (!big)
                {
                    freezeAcc[i] += d / maxHp[i];
                    if (freezeAcc[i] >= 0.35f) { freezeAcc[i] = 0f; freezeT[i] = 1.4f; }
                }
                break;
            case 3:
                if (Rand() < 0.25f * ail) { shockT[i] = 4f; shockAmp[i] = 0.2f * ShockMul; }
                break;
        }
        if (s.Chill) chillT[i] = MathF.Max(chillT[i], 2f);
        float dm = DotMul * (s.DotMulS > 0f ? s.DotMulS : 1f);
        if (s.Bleed > 0f && Rand() < s.Bleed) { bleedDps[i] = MathF.Max(bleedDps[i], d * 0.35f * dm); bleedT[i] = 4f; }
        if (s.Poison > 0f && Rand() < s.Poison) { poisonDps[i] = MathF.Min(maxHp[i] * 0.6f, poisonDps[i] + d * 0.22f * dm); poisonT[i] = 3f; }
        if (s.Wither > 0f) { markT[i] = MathF.Max(markT[i], 2.5f); markAmp[i] = MathF.Min(0.45f, markAmp[i] + s.Wither); }
        if (s.Curse > 0f) { markT[i] = MathF.Max(markT[i], 3f); markAmp[i] = MathF.Max(markAmp[i], s.Curse); }
        if (s.Prolif) prolifF[i] = 1;
        if (s.Knock > 0f && !big && beh[i] != 6)
        {
            float ddx = px[i] - plx, ddz = pz[i] - plz; float l = MathF.Sqrt(ddx * ddx + ddz * ddz) + 0.001f;
            float k = s.Knock / MathF.Max(0.6f, rad[i] * 2f);
            kx[i] += ddx / l * k; kz[i] += ddz / l * k;
        }
        float ex2 = MathF.Max(ExecuteThreshold, s.ExecuteT);
        if (ex2 > 0f && !big && hp[i] > 0f && hp[i] < maxHp[i] * ex2) hp[i] = 0f;
        if (hp[i] <= 0f)
        {
            float bx = px[i], bz = pz[i];
            Kill(i, s.Slot, true);
            if (s.DeathExplode > 0f && Rand() < s.DeathExplode && booms.Count < 48)
            {
                var sp = s; sp.Dmg *= 0.6f; sp.DeathExplode = 0f; sp.Knock = 0f;
                booms.Add(new PendingBoom { X = bx, Z = bz, R = 2.4f, Spec = sp });
            }
            return true;
        }
        return false;
    }

    void FlushBooms()
    {
        int guard = 0;
        while (booms.Count > 0 && guard++ < 64)
        {
            var b = booms[booms.Count - 1]; booms.RemoveAt(booms.Count - 1);
            var sp = b.Spec;
            CircleInternal(b.X, b.Z, b.R, ref sp, 1f, -1);
            Ev(EV_RING, b.X, b.Z, b.R, sp.Type, 0);
        }
    }

    int CircleInternal(float x, float z, float r, ref HitSpec s, float mult, int skip)
    {
        GStamp(x, z, r * 1.1f, 1f, 0.55f, TintOf(s.Type), 0, 0, 0, 0.9f);
        int hits = 0;
        float reach = r + 2.2f;
        int x0 = (int)((x - reach + 64f) / HCell), x1 = (int)((x + reach + 64f) / HCell);
        int z0 = (int)((z - reach + 64f) / HCell), z1 = (int)((z + reach + 64f) / HCell);
        if (x0 < 0) x0 = 0; if (z0 < 0) z0 = 0; if (x1 >= hw) x1 = hw - 1; if (z1 >= hw) z1 = hw - 1;
        for (int cz2 = z0; cz2 <= z1; cz2++)
            for (int cx2 = x0; cx2 <= x1; cx2++)
            {
                int c = cz2 * hw + cx2;
                for (int k = hStart[c], e = hStart[c + 1]; k < e; k++)
                {
                    int i = hItems[k];
                    if (!alive[i] || i == skip) continue;
                    float dx = px[i] - x, dz = pz[i] - z, rr = r + rad[i];
                    if (dx * dx + dz * dz <= rr * rr) { ApplyDamage(i, ref s, mult); hits++; }
                }
            }
        return hits;
    }

    /// <summary>Dano em círculo com o spec atual. Devolve nº de acertos.</summary>
    public int HitCircle(float x, float z, float r)
    {
        int n = CircleInternal(x, z, r, ref cur, 1f, -1);
        FlushBooms();
        return n;
    }

    /// <summary>Dano em cone (dir normalizada, cosHalf = cos do meio-ângulo).</summary>
    public int HitCone(float x, float z, float dx, float dz, float r, float cosHalf)
    {
        GStamp(x + dx * r * 0.55f, z + dz * r * 0.55f, r * 0.62f, 1f, 0.5f, TintOf(cur.Type), dx, dz, 1, 1f);
        int hits = 0;
        float reach = r + 2.2f;
        int x0 = (int)((x - reach + 64f) / HCell), x1 = (int)((x + reach + 64f) / HCell);
        int z0 = (int)((z - reach + 64f) / HCell), z1 = (int)((z + reach + 64f) / HCell);
        if (x0 < 0) x0 = 0; if (z0 < 0) z0 = 0; if (x1 >= hw) x1 = hw - 1; if (z1 >= hw) z1 = hw - 1;
        for (int cz2 = z0; cz2 <= z1; cz2++)
            for (int cx2 = x0; cx2 <= x1; cx2++)
            {
                int c = cz2 * hw + cx2;
                for (int k = hStart[c], e = hStart[c + 1]; k < e; k++)
                {
                    int i = hItems[k];
                    if (!alive[i]) continue;
                    float ex = px[i] - x, ez = pz[i] - z, rr = r + rad[i];
                    float d2 = ex * ex + ez * ez;
                    if (d2 > rr * rr) continue;
                    float d = MathF.Sqrt(d2);
                    if (d > rad[i] + 0.6f && (ex * dx + ez * dz) / d < cosHalf) continue;
                    ApplyDamage(i, ref cur, 1f); hits++;
                }
            }
        FlushBooms();
        return hits;
    }

    /// <summary>Dano em faixa (segmento com meia-largura).</summary>
    public int HitLine(float x0f, float z0f, float x1f, float z1f, float halfWidth)
    {
        int hits = 0;
        float lx = x1f - x0f, lz = z1f - z0f; float len2 = lx * lx + lz * lz + 0.0001f;
        for (int a = aliveCount - 1; a >= 0; a--)
        {
            int i = aliveIdx[a];
            float t = ((px[i] - x0f) * lx + (pz[i] - z0f) * lz) / len2;
            if (t < 0f) t = 0f; else if (t > 1f) t = 1f;
            float ex = px[i] - (x0f + lx * t), ez = pz[i] - (z0f + lz * t), rr = halfWidth + rad[i];
            if (ex * ex + ez * ez <= rr * rr) { ApplyDamage(i, ref cur, 1f); hits++; }
        }
        FlushBooms();
        return hits;
    }

    public bool HitHandle(int handle)
    {
        int i = Resolve(handle); if (i < 0) return false;
        ApplyDamage(i, ref cur, 1f); FlushBooms(); return true;
    }

    /// <summary>Corrente: acerta `first` e salta para os mais próximos ainda não atingidos. Devolve os pontos [x,z,...].</summary>
    public float[] ChainHit(int first, float jumpRange, int jumps)
    {
        var pts = new List<float>(jumps * 2 + 2);
        var hit = new List<int>(jumps + 1);
        int i = Resolve(first);
        while (i >= 0 && hit.Count <= jumps)
        {
            float x = px[i], z = pz[i];
            pts.Add(x); pts.Add(z); hit.Add(Handle(i));
            GStamp(x, z, 1.1f, 0.8f, 0.3f, TintOf(cur.Type), 0, 0, 0, 1f);
            ApplyDamage(i, ref cur, 1f);
            i = NearestInternal(x, z, jumpRange, hit);
        }
        FlushBooms();
        return pts.ToArray();
    }

    public void Mark(int handle, float amp, float dur) { int i = Resolve(handle); if (i >= 0) { markT[i] = dur; markAmp[i] = amp; } }

    // ================================================================== consultas
    int NearestInternal(float x, float z, float maxR, List<int> exclude)
    {
        int best = -1; float bestD = maxR * maxR;
        int cxi = (int)((x + 64f) / HCell), czi = (int)((z + 64f) / HCell);
        int rings = (int)MathF.Ceiling(maxR / HCell) + 1;
        for (int ring = 0; ring <= rings; ring++)
        {
            if (best >= 0)
            {
                float minPossible = (ring - 1) * HCell;
                if (minPossible > 0 && minPossible * minPossible > bestD) break;
            }
            for (int dz = -ring; dz <= ring; dz++)
            {
                int zz = czi + dz; if (zz < 0 || zz >= hw) continue;
                bool edgeRow = dz == -ring || dz == ring;
                for (int dx = -ring; dx <= ring; dx += (edgeRow ? 1 : 2 * ring > 0 ? 2 * ring : 1))
                {
                    int xx = cxi + dx; if (xx < 0 || xx >= hw) continue;
                    int c = zz * hw + xx;
                    for (int k = hStart[c], e = hStart[c + 1]; k < e; k++)
                    {
                        int i = hItems[k];
                        if (!alive[i]) continue;
                        float ex = px[i] - x, ez = pz[i] - z; float d2 = ex * ex + ez * ez;
                        if (d2 >= bestD) continue;
                        if (exclude != null && exclude.Contains(Handle(i))) continue;
                        bestD = d2; best = i;
                    }
                }
            }
        }
        return best;
    }

    public int Nearest(float x, float z, float maxR) { int i = NearestInternal(x, z, maxR, null); return i < 0 ? -1 : Handle(i); }

    /// <summary>Inimigo no ponto mais denso dentro do alcance (para a mira "Mais denso").</summary>
    public int Densest(float x, float z, float maxR)
    {
        int x0 = (int)((x - maxR + 64f) / HCell), x1 = (int)((x + maxR + 64f) / HCell);
        int z0 = (int)((z - maxR + 64f) / HCell), z1 = (int)((z + maxR + 64f) / HCell);
        if (x0 < 1) x0 = 1; if (z0 < 1) z0 = 1; if (x1 >= hw - 1) x1 = hw - 2; if (z1 >= hw - 1) z1 = hw - 2;
        int bestC = -1, bestScore = 0;
        for (int zz = z0; zz <= z1; zz++)
            for (int xx = x0; xx <= x1; xx++)
            {
                int c = zz * hw + xx; int n = hCount[c];
                if (n == 0) continue;
                int score = n * 2 + hCount[c - 1] + hCount[c + 1] + hCount[c - hw] + hCount[c + hw];
                if (score > bestScore)
                {
                    float ccx = (xx + 0.5f) * HCell - 64f - x, ccz = (zz + 0.5f) * HCell - 64f - z;
                    if (ccx * ccx + ccz * ccz > maxR * maxR) continue;
                    bestScore = score; bestC = c;
                }
            }
        if (bestC < 0) return -1;
        for (int k = hStart[bestC], e = hStart[bestC + 1]; k < e; k++) { int i = hItems[k]; if (alive[i]) return Handle(i); }
        return -1;
    }

    public int Strongest(float x, float z, float maxR, bool unmarkedFirst)
    {
        int best = -1; float bestHp = -1f; float r2 = maxR * maxR;
        for (int a = 0; a < aliveCount; a++)
        {
            int i = aliveIdx[a];
            float ex = px[i] - x, ez = pz[i] - z; if (ex * ex + ez * ez > r2) continue;
            float score = maxHp[i] * (unmarkedFirst && markT[i] > 0.5f ? 0.001f : 1f);
            if (score > bestHp) { bestHp = score; best = i; }
        }
        return best < 0 ? -1 : Handle(best);
    }

    public int RandomInRange(float x, float z, float maxR)
    {
        int pick = -1, seen = 0; float r2 = maxR * maxR;
        int step = aliveCount > 600 ? 3 : 1;
        for (int a = (int)(Rand() * step); a < aliveCount; a += step)
        {
            int i = aliveIdx[a];
            float ex = px[i] - x, ez = pz[i] - z; if (ex * ex + ez * ez > r2) continue;
            seen++;
            if (rng.Next(seen) == 0) pick = i;
        }
        return pick < 0 ? -1 : Handle(pick);
    }

    public int FirstInCircle(float x, float z, float r)
    {
        int c0x = (int)((x - r - 1.5f + 64f) / HCell), c1x = (int)((x + r + 1.5f + 64f) / HCell);
        int c0z = (int)((z - r - 1.5f + 64f) / HCell), c1z = (int)((z + r + 1.5f + 64f) / HCell);
        if (c0x < 0) c0x = 0; if (c0z < 0) c0z = 0; if (c1x >= hw) c1x = hw - 1; if (c1z >= hw) c1z = hw - 1;
        for (int zz = c0z; zz <= c1z; zz++)
            for (int xx = c0x; xx <= c1x; xx++)
            {
                int c = zz * hw + xx;
                for (int k = hStart[c], e = hStart[c + 1]; k < e; k++)
                {
                    int i = hItems[k]; if (!alive[i]) continue;
                    float ex = px[i] - x, ez = pz[i] - z, rr = r + rad[i];
                    if (ex * ex + ez * ez <= rr * rr) return Handle(i);
                }
            }
        return -1;
    }

    public bool IsAlive(int handle) => Resolve(handle) >= 0;
    public Vector2 GetPos(int handle) { int i = Resolve(handle); return i < 0 ? new Vector2(float.NaN, float.NaN) : new Vector2(px[i], pz[i]); }
    public float GetHp(int handle) { int i = Resolve(handle); return i < 0 ? 0f : hp[i]; }
    public float GetMaxHp(int handle) { int i = Resolve(handle); return i < 0 ? 0f : maxHp[i]; }
    public float GetShield(int handle) { int i = Resolve(handle); return i < 0 ? 0f : shield[i]; }
    public int GetFlags(int handle) { int i = Resolve(handle); return i < 0 ? 0 : flags[i]; }
    public void SetPos(int handle, float x, float z) { int i = Resolve(handle); if (i >= 0) { px[i] = x; pz[i] = z; } }
    public void SetTarget(int handle, float x, float z) { int i = Resolve(handle); if (i >= 0) { tgtX[i] = x; tgtZ[i] = z; hasTgt[i] = true; } }
    public void ClearTarget(int handle) { int i = Resolve(handle); if (i >= 0) hasTgt[i] = false; }
    public void SetSpeed(int handle, float speed) { int i = Resolve(handle); if (i >= 0) spd[i] = speed; }
    public void SetHp(int handle, float value) { int i = Resolve(handle); if (i >= 0) hp[i] = MathF.Min(value, maxHp[i]); }
    public void Heal(int handle, float amount) { int i = Resolve(handle); if (i >= 0) hp[i] = MathF.Min(maxHp[i], hp[i] + amount); }
    public void SetFlag(int handle, int flag, bool on) { int i = Resolve(handle); if (i >= 0) flags[i] = on ? (flags[i] | flag) : (flags[i] & ~flag); }
    public void ClearFlagAll(int flag) { for (int a = 0; a < aliveCount; a++) flags[aliveIdx[a]] &= ~flag; }
    public void KillHandle(int handle) { int i = Resolve(handle); if (i >= 0) Kill(i, -1, false); }
    public int AliveCount() => aliveCount;
    public int ProjCount() => projCount;
    public int PickupCount() => pickCount;
    public double GetSkillDamage(int slot) => slot >= 0 && slot < 16 ? skillDamage[slot] : 0;
    public void ResetSkillDamage() { Array.Clear(skillDamage, 0, 16); }
    public bool IsBlocked(float x, float z) => BlockedAt(x, z);

    public float[] TakeEvents() { var a = events.ToArray(); events.Clear(); return a; }
    public float[] TakeCollected() { var a = collected.ToArray(); collected.Clear(); return a; }
    public float TakeLeech() { float v = leechAcc; leechAcc = 0; return v; }

    /// <summary>Números de dano agregados por célula: [x, z, valor, flags(tipo | 8=crítico)] × n.</summary>
    public float[] TakeDamageNumbers(int max)
    {
        var res = new List<float>(max * 4);
        for (int n = 0; n < max; n++)
        {
            int best = -1; float bs = 0.5f;
            for (int c = 0; c < numSum.Length; c++) if (numSum[c] > bs) { bs = numSum[c]; best = c; }
            if (best < 0) break;
            res.Add(numX[best] / numN[best]); res.Add(numZ[best] / numN[best]); res.Add(numSum[best]); res.Add(numFlags[best]);
            numSum[best] = 0;
        }
        Array.Clear(numSum, 0, numSum.Length); Array.Clear(numX, 0, numX.Length); Array.Clear(numZ, 0, numZ.Length);
        Array.Clear(numN, 0, numN.Length); Array.Clear(numFlags, 0, numFlags.Length);
        return res.ToArray();
    }

    // ================================================================== projéteis
    int NewProj()
    {
        if (projCount >= MaxProj) return -1;
        return projCount++;
    }

    public void FireProjectile(float x, float z, float dx, float dz, float speed, float life, float radius, int pierce, int chain, int fork, float explodeR, int shards)
    {
        int j = NewProj(); if (j < 0) return;
        jx[j] = x; jz[j] = z; jdx[j] = dx; jdz[j] = dz; jSpeed[j] = speed; jLife[j] = life; jRad[j] = radius;
        jPierce[j] = pierce; jChain[j] = chain; jFork[j] = fork; jExplode[j] = explodeR; jShards[j] = shards;
        jH0[j] = jH1[j] = jH2[j] = jH3[j] = -1; jHostile[j] = false; jSpec[j] = cur;
        jRet[j] = nextReturns; jRico[j] = nextRico;
    }

    public void FireEnemyProjectile(float x, float z, float dx, float dz, float speed, float life, float radius, float damage, int dtype)
    {
        int j = NewProj(); if (j < 0) return;
        jx[j] = x; jz[j] = z; jdx[j] = dx; jdz[j] = dz; jSpeed[j] = speed; jLife[j] = life; jRad[j] = radius;
        jPierce[j] = 0; jChain[j] = 0; jFork[j] = 0; jExplode[j] = 0; jShards[j] = 0;
        jH0[j] = jH1[j] = jH2[j] = jH3[j] = -1; jHostile[j] = true; jRet[j] = 0; jRico[j] = 0;
        jSpec[j] = new HitSpec { Dmg = damage, Type = dtype };
    }

    public void ClearEnemyProjectiles()
    {
        for (int j = projCount - 1; j >= 0; j--) if (jHostile[j]) RemoveProj(j);
    }

    void RemoveProj(int j)
    {
        int l = --projCount;
        if (j == l) return;
        jx[j] = jx[l]; jz[j] = jz[l]; jdx[j] = jdx[l]; jdz[j] = jdz[l]; jSpeed[j] = jSpeed[l]; jLife[j] = jLife[l]; jRad[j] = jRad[l];
        jPierce[j] = jPierce[l]; jChain[j] = jChain[l]; jFork[j] = jFork[l]; jExplode[j] = jExplode[l]; jShards[j] = jShards[l];
        jH0[j] = jH0[l]; jH1[j] = jH1[l]; jH2[j] = jH2[l]; jH3[j] = jH3[l]; jHostile[j] = jHostile[l]; jSpec[j] = jSpec[l];
        jRet[j] = jRet[l]; jRico[j] = jRico[l];
    }

    void StepProjectiles(float dt)
    {
        var excl = new List<int>(4);
        for (int j = projCount - 1; j >= 0; j--)
        {
            jLife[j] -= dt;
            float nx = jx[j] + jdx[j] * jSpeed[j] * dt, nz = jz[j] + jdz[j] * jSpeed[j] * dt;
            jx[j] = nx; jz[j] = nz;
            if (jLife[j] <= 0f || MathF.Abs(nx) > half + 2f || MathF.Abs(nz) > half + 2f)
            {
                if (!jHostile[j] && Redirect(j, nx, nz, excl)) continue;
                RemoveProj(j); continue;
            }
            if (jHostile[j])
            {
                if (BlockedAt(nx, nz)) { RemoveProj(j); continue; }
                float ex = nx - plx, ez = nz - plz, rr = jRad[j] + PlayerRadius;
                if (ex * ex + ez * ez <= rr * rr)
                {
                    Ev(EV_PLAYER_HIT, jSpec[j].Dmg, jSpec[j].Type, nx - jdx[j], nz - jdz[j], 1);
                    RemoveProj(j);
                }
                continue;
            }
            // contra inimigos
            int c0x = (int)((nx - 2.4f + 64f) / HCell), c1x = (int)((nx + 2.4f + 64f) / HCell);
            int c0z = (int)((nz - 2.4f + 64f) / HCell), c1z = (int)((nz + 2.4f + 64f) / HCell);
            if (c0x < 0) c0x = 0; if (c0z < 0) c0z = 0; if (c1x >= hw) c1x = hw - 1; if (c1z >= hw) c1z = hw - 1;
            int target = -1;
            for (int zz = c0z; zz <= c1z && target < 0; zz++)
                for (int xx = c0x; xx <= c1x && target < 0; xx++)
                {
                    int c = zz * hw + xx;
                    for (int k = hStart[c], e = hStart[c + 1]; k < e; k++)
                    {
                        int i = hItems[k]; if (!alive[i]) continue;
                        float ex = px[i] - nx, ez = pz[i] - nz, rr = jRad[j] + rad[i];
                        if (ex * ex + ez * ez > rr * rr) continue;
                        int h = Handle(i);
                        if (h == jH0[j] || h == jH1[j] || h == jH2[j] || h == jH3[j]) continue;
                        target = i; break;
                    }
                }
            if (target < 0) continue;
            int th = Handle(target);
            jH3[j] = jH2[j]; jH2[j] = jH1[j]; jH1[j] = jH0[j]; jH0[j] = th;
            var sp = jSpec[j];
            float hx = px[target], hz = pz[target];
            ApplyDamage(target, ref sp, 1f);
            if (jExplode[j] <= 0f && projHitEv < MaxProjHitEv)
            {
                projHitEv++;
                Ev(EV_PROJ_HIT, hx, hz, sp.Type, sp.Slot, MathF.Atan2(jdx[j], jdz[j]));
            }
            if (jExplode[j] > 0f)
            {
                CircleInternal(hx, hz, jExplode[j], ref sp, 0.7f, target);
                Ev(EV_RING, hx, hz, jExplode[j], sp.Type, 0);
            }
            if (jShards[j] > 0)
            {
                var save = cur; cur = sp; cur.Dmg *= 0.5f;
                for (int s = 0; s < jShards[j]; s++)
                {
                    float ang = (s % 2 == 0 ? 1f : -1f) * (1.0f + 0.5f * (s / 2));
                    float ca = MathF.Cos(ang), sa = MathF.Sin(ang);
                    int n = projCount;
                    FireProjectile(hx, hz, jdx[j] * ca - jdz[j] * sa, jdx[j] * sa + jdz[j] * ca, jSpeed[j] * 0.8f, 0.4f, jRad[j] * 0.7f, 1, 0, 0, 0f, 0);
                    if (projCount > n) jH0[n] = th;
                }
                cur = save;
            }
            if (jFork[j] > 0)
            {
                var save = cur; cur = sp;
                for (int s = -1; s <= 1; s += 2)
                {
                    float ang = 0.45f * s; float ca = MathF.Cos(ang), sa = MathF.Sin(ang);
                    int n = projCount;
                    FireProjectile(hx, hz, jdx[j] * ca - jdz[j] * sa, jdx[j] * sa + jdz[j] * ca, jSpeed[j], MathF.Max(jLife[j], 0.5f), jRad[j], jPierce[j], jChain[j], 0, jExplode[j], jShards[j]);
                    if (projCount > n) jH0[n] = th;
                }
                cur = save;
                RemoveProj(j);
                continue;
            }
            if (jChain[j] > 0)
            {
                excl.Clear(); excl.Add(jH0[j]); excl.Add(jH1[j]); excl.Add(jH2[j]); excl.Add(jH3[j]);
                int nxt = NearestInternal(hx, hz, 7.5f, excl);
                if (nxt >= 0)
                {
                    jChain[j]--;
                    float ddx = px[nxt] - hx, ddz = pz[nxt] - hz; float l = MathF.Sqrt(ddx * ddx + ddz * ddz) + 0.001f;
                    jdx[j] = ddx / l; jdz[j] = ddz / l; jx[j] = hx; jz[j] = hz; jLife[j] = MathF.Max(jLife[j], l / jSpeed[j] + 0.1f);
                    continue;
                }
            }
            if (jPierce[j] > 0) { jPierce[j]--; continue; }
            if (Redirect(j, hx, hz, excl)) continue;
            RemoveProj(j);
        }
        FlushBooms();
    }

    /// <summary>Fim de vida do projétil do jogador: ricocheteia para o inimigo mais próximo (Ricochete)
    /// ou volta para o jogador (Retorno). Devolve true se o projétil continua.</summary>
    bool Redirect(int j, float x, float z, List<int> excl)
    {
        if (jRico[j] > 0)
        {
            excl.Clear(); excl.Add(jH0[j]); excl.Add(jH1[j]);
            int nxt = NearestInternal(x, z, 10f, excl);
            if (nxt >= 0)
            {
                jRico[j]--;
                float ddx = px[nxt] - x, ddz = pz[nxt] - z; float l = MathF.Sqrt(ddx * ddx + ddz * ddz) + 0.001f;
                jdx[j] = ddx / l; jdz[j] = ddz / l; jx[j] = x; jz[j] = z; jLife[j] = l / jSpeed[j] + 0.25f;
                return true;
            }
        }
        if (jRet[j] > 0)
        {
            jRet[j]--;
            float ddx = plx - x, ddz = plz - z; float l = MathF.Sqrt(ddx * ddx + ddz * ddz) + 0.001f;
            jdx[j] = ddx / l; jdz[j] = ddz / l; jx[j] = x; jz[j] = z; jLife[j] = l / jSpeed[j] + 0.1f;
            jH0[j] = jH1[j] = jH2[j] = jH3[j] = -1;
            jPierce[j] = Math.Max(jPierce[j], 99);
            return true;
        }
        return false;
    }

    // ================================================================== coletáveis
    /// <summary>kind: 0 XP, 1 moeda, 2 item, 3 chave, 4 cura. value: quantidade/índice (interpretado pelo GDScript).</summary>
    public void SpawnPickup(int kind, float x, float z, float value, Color color, float size, bool beam)
    {
        if (kind == 0 && pickCount >= MaxPickups - 400) { overflowXp += value; return; }
        if (pickCount >= MaxPickups) return;
        int c = pickCount++;
        if (kind == 0 && overflowXp > 0f) { value += overflowXp; overflowXp = 0f; }
        cx[c] = x; cz[c] = z; cKind[c] = (byte)kind; cVal[c] = value; cAge[c] = 0f; cSize[c] = size; cFly[c] = false; cBeam[c] = beam; cCol[c] = color;
    }

    public void VacuumAll() { for (int c = 0; c < pickCount; c++) cFly[c] = true; }

    void StepPickups(float dt)
    {
        float m2 = MagnetRadius * MagnetRadius;
        for (int c = pickCount - 1; c >= 0; c--)
        {
            cAge[c] += dt;
            float ex = plx - cx[c], ez = plz - cz[c]; float d2 = ex * ex + ez * ez;
            if (!cFly[c]) { if (d2 < m2 && cAge[c] > 0.25f) { cFly[c] = true; cAge[c] = 0.25f; } else continue; }
            float d = MathF.Sqrt(d2) + 0.0001f;
            float sp = (10f + (cAge[c] - 0.25f) * 45f) * dt;
            if (d <= sp + 0.6f)
            {
                collected.Add(cKind[c]); collected.Add(cVal[c]);
                int l = --pickCount;
                if (c != l) { cx[c] = cx[l]; cz[c] = cz[l]; cKind[c] = cKind[l]; cVal[c] = cVal[l]; cAge[c] = cAge[l]; cSize[c] = cSize[l]; cFly[c] = cFly[l]; cBeam[c] = cBeam[l]; cCol[c] = cCol[l]; }
                continue;
            }
            cx[c] += ex / d * sp; cz[c] += ez / d * sp;
        }
    }

    // ================================================================== flow field
    void UpdateFlow()
    {
        int pcx = (int)((plx + half) / gcell), pcz = (int)((plz + half) / gcell);
        if (pcx < 0) pcx = 0; else if (pcx >= gw) pcx = gw - 1;
        if (pcz < 0) pcz = 0; else if (pcz >= gw) pcz = gw - 1;
        int pc = pcz * gw + pcx;
        if (pc == lastPlayerCell) return;
        lastPlayerCell = pc;
        int n = gw * gw;
        for (int i = 0; i < n; i++) fdist[i] = int.MaxValue;
        int qh = 0, qt = 0;
        fdist[pc] = 0; bfsQueue[qt++] = pc;
        while (qh < qt)
        {
            int c = bfsQueue[qh++]; int cxi = c % gw, czi = c / gw; int d = fdist[c] + 1;
            if (cxi > 0 && blocked[c - 1] == 0 && fdist[c - 1] > d) { fdist[c - 1] = d; bfsQueue[qt++] = c - 1; }
            if (cxi < gw - 1 && blocked[c + 1] == 0 && fdist[c + 1] > d) { fdist[c + 1] = d; bfsQueue[qt++] = c + 1; }
            if (czi > 0 && blocked[c - gw] == 0 && fdist[c - gw] > d) { fdist[c - gw] = d; bfsQueue[qt++] = c - gw; }
            if (czi < gw - 1 && blocked[c + gw] == 0 && fdist[c + gw] > d) { fdist[c + gw] = d; bfsQueue[qt++] = c + gw; }
        }
        for (int czi = 0; czi < gw; czi++)
            for (int cxi = 0; cxi < gw; cxi++)
            {
                int c = czi * gw + cxi;
                float wx = (cxi + 0.5f) * gcell - half, wz = (czi + 0.5f) * gcell - half;
                // linha de visão até o jogador (marcha de 1 m)
                float ddx = plx - wx, ddz = plz - wz; float len = MathF.Sqrt(ddx * ddx + ddz * ddz);
                bool clear = true;
                int steps = (int)(len / 1.0f);
                for (int s = 1; s < steps; s++)
                {
                    float t = s / (float)steps;
                    if (BlockedAt(wx + ddx * t, wz + ddz * t)) { clear = false; break; }
                }
                los[c] = clear;
                // direção para o vizinho de menor distância
                int best = fdist[c]; float fx = 0, fz = 0;
                for (int oz = -1; oz <= 1; oz++)
                    for (int ox = -1; ox <= 1; ox++)
                    {
                        if (ox == 0 && oz == 0) continue;
                        int nx2 = cxi + ox, nz2 = czi + oz;
                        if (nx2 < 0 || nz2 < 0 || nx2 >= gw || nz2 >= gw) continue;
                        int nc = nz2 * gw + nx2;
                        if (blocked[nc] != 0) continue;
                        if (ox != 0 && oz != 0 && (blocked[czi * gw + nx2] != 0 || blocked[nz2 * gw + cxi] != 0)) continue;
                        if (fdist[nc] < best) { best = fdist[nc]; fx = ox; fz = oz; }
                    }
                float fl = MathF.Sqrt(fx * fx + fz * fz);
                if (fl > 0) { fx /= fl; fz /= fl; }
                flowX[c] = fx; flowZ[c] = fz;
            }
    }

    // ================================================================== passo
    void BuildHash()
    {
        Array.Clear(hCount, 0, hCount.Length);
        for (int a = 0; a < aliveCount; a++) { int i = aliveIdx[a]; hCount[HCellOf(px[i], pz[i])]++; }
        int acc = 0;
        for (int c = 0; c < hCount.Length; c++) { hStart[c] = acc; acc += hCount[c]; }
        hStart[hCount.Length] = acc;
        // preenche usando cursor temporário em hStart (restaurado depois)
        for (int a = 0; a < aliveCount; a++)
        {
            int i = aliveIdx[a]; int c = HCellOf(px[i], pz[i]);
            hItems[hStart[c]++] = i;
        }
        for (int c = hCount.Length - 1; c > 0; c--) hStart[c] = hStart[c - 1];
        hStart[0] = 0;
    }

    /// <summary>Reconstrói o spatial hash sem avançar a simulação (usar após spawns antes de consultas).</summary>
    public void RefreshHash() { BuildHash(); }

    public void Step(float dt, float playerX, float playerZ)
    {
        var sw = Stopwatch.StartNew();
        time += dt;
        plx = playerX; plz = playerZ;
        if (fdist != null) UpdateFlow();
        BuildHash();
        if (!Frozen) StepEnemies(dt); else StepAilmentsOnly(dt);
        BuildHash();
        projHitEv = 0;
        StepProjectiles(dt);
        StepPickups(dt);
        StepGrass(dt);
        for (int d = dyCount - 1; d >= 0; d--)
        {
            dyT[d] -= dt;
            if (dyT[d] <= 0f)
            {
                int l = --dyCount;
                dyX[d] = dyX[l]; dyZ[d] = dyZ[l]; dyR[d] = dyR[l]; dyH[d] = dyH[l]; dyT[d] = dyT[l]; dyC[d] = dyC[l];
                dyType[d] = dyType[l]; dyFx[d] = dyFx[l]; dyFz[d] = dyFz[l]; dyPh[d] = dyPh[l];
            }
        }
        WriteBuffers();
        sw.Stop();
        LastStepMs = sw.Elapsed.TotalMilliseconds;
    }

    void TickAilments(int i, float dt)
    {
        if (flash[i] > 0f) flash[i] -= dt;
        if (spawnT[i] > 0f) spawnT[i] -= dt;
        if (auxT[i] > 0f) auxT[i] -= dt;
        if (atkCd[i] > 0f) atkCd[i] -= dt;
        if (chillT[i] > 0f) chillT[i] -= dt;
        if (freezeT[i] > 0f) freezeT[i] -= dt;
        if (shockT[i] > 0f) shockT[i] -= dt;
        if (markT[i] > 0f) markT[i] -= dt;
        float dot = 0f; int dtp = 0;
        if (burnT[i] > 0f) { burnT[i] -= dt; dot += burnDps[i] * dt; dtp = 1; if (burnT[i] <= 0f) burnDps[i] = 0f; }
        if (bleedT[i] > 0f) { bleedT[i] -= dt; dot += bleedDps[i] * dt * (moved[i] ? 2f : 1f); if (bleedT[i] <= 0f) bleedDps[i] = 0f; }
        if (poisonT[i] > 0f) { poisonT[i] -= dt; dot += poisonDps[i] * dt; if (dtp == 0) dtp = 4; if (poisonT[i] <= 0f) poisonDps[i] = 0f; }
        if (dot > 0f)
        {
            if (shockT[i] > 0f) dot *= 1f + shockAmp[i];
            if (markT[i] > 0f) dot *= 1f + markAmp[i];
            hp[i] -= dot;
            int s = dotSlot[i]; if (s >= 0 && s < 16) skillDamage[s] += dot;
            AddNumber(px[i], pz[i], dot, dtp, false);
        }
        int fl = flags[i];
        if ((fl & F_REGEN) != 0 && hp[i] > 0f) hp[i] = MathF.Min(maxHp[i], hp[i] + maxHp[i] * 0.015f * dt);
        if ((fl & F_ESCUDADO) != 0)
        {
            if (shieldCd[i] > 0f) shieldCd[i] -= dt;
            else if (shield[i] < maxHp[i] * 0.3f) shield[i] = MathF.Min(maxHp[i] * 0.3f, shield[i] + maxHp[i] * 0.08f * dt);
        }
    }

    void StepAilmentsOnly(float dt)
    {
        for (int a = aliveCount - 1; a >= 0; a--)
        {
            int i = aliveIdx[a];
            TickAilments(i, dt);
            if (hp[i] <= 0f) Kill(i, dotSlot[i], false);
        }
    }

    void StepEnemies(float dt)
    {
        float pr = PlayerRadius;
        for (int a = aliveCount - 1; a >= 0; a--)
        {
            int i = aliveIdx[a];
            TickAilments(i, dt);
            if (hp[i] <= 0f) { Kill(i, dotSlot[i], false); continue; }

            float x = px[i], z = pz[i];
            float tdx = plx - x, tdz = plz - z;
            float dist = MathF.Sqrt(tdx * tdx + tdz * tdz) + 0.0001f;
            float ux = tdx / dist, uz = tdz / dist;      // direção direta ao jogador
            float mvx = 0f, mvz = 0f;                    // direção de movimento desejada
            float speed = spd[i] * EnemySpeedMul;
            int b = beh[i];
            bool frozen = freezeT[i] > 0f;
            if (chillT[i] > 0f) speed *= 0.65f;

            // direção pela flow field (ou direta se houver linha de visão)
            float sx = ux, sz = uz;
            bool onDecoy = false;
            if (decoyOn && (b == 0 || b == 3))
            {
                float gx = decoyX - x, gz = decoyZ - z; float gd = gx * gx + gz * gz;
                if (gd < decoyR * decoyR && gd > 0.0001f) { gd = MathF.Sqrt(gd); sx = gx / gd; sz = gz / gd; onDecoy = true; }
            }
            if (fdist != null && b != 7 && b != 6 && !onDecoy)
            {
                int cxi = (int)((x + half) / gcell), czi = (int)((z + half) / gcell);
                if (cxi >= 0 && czi >= 0 && cxi < gw && czi < gw)
                {
                    int c = czi * gw + cxi;
                    if (!los[c] && (flowX[c] != 0f || flowZ[c] != 0f)) { sx = flowX[c]; sz = flowZ[c]; }
                }
            }

            if (!frozen)
            {
                switch (b)
                {
                    case 0: // perseguidor
                        mvx = sx; mvz = sz;
                        break;
                    case 1: // atirador
                        if (state[i] == 1)
                        {
                            timer[i] -= dt; flash[i] = 0.05f;
                            if (timer[i] <= 0f)
                            {
                                FireEnemyProjectile(x, z, ux, uz, 9.5f, 3.2f, 0.32f, dmg[i], 0);
                                state[i] = 0; timer[i] = 2.4f + Rand() * 1.2f;
                            }
                        }
                        else
                        {
                            if (dist > 10.5f) { mvx = sx; mvz = sz; }
                            else if (dist < 6f) { mvx = -ux * 0.6f; mvz = -uz * 0.6f; }
                            if (dist < 13f) { timer[i] -= dt; if (timer[i] <= 0f) { state[i] = 1; timer[i] = 0.75f; } }
                        }
                        break;
                    case 2: // xamã
                        if (dist > 9.5f) { mvx = sx; mvz = sz; }
                        else if (dist < 6.5f) { mvx = -ux * 0.7f; mvz = -uz * 0.7f; }
                        timer[i] -= dt;
                        if (timer[i] <= 0f)
                        {
                            timer[i] = 4f;
                            HealAround(i, 6f, 0.12f);
                            Ev(EV_HEAL, x, z, 6f, 0, 0);
                        }
                        break;
                    case 3: // explosivo
                        if (state[i] == 1)
                        {
                            timer[i] -= dt; flash[i] = 0.05f;
                            if (timer[i] <= 0f)
                            {
                                Ev(EV_RING, x, z, 2.8f, 1, 1);
                                GrassBlast(x, z, 2.8f, 1);
                                if (dist < 2.8f + pr) Ev(EV_PLAYER_HIT, dmg[i], 1, x, z, 2);
                                Kill(i, -1, false);
                                continue;
                            }
                        }
                        else
                        {
                            mvx = sx; mvz = sz;
                            if (dist < 1.7f + pr + rad[i]) { state[i] = 1; timer[i] = 0.8f; Ev(EV_TELEGRAPH, x, z, 2.8f, 0.8f, 0); }
                        }
                        break;
                    case 4: // invocador
                        if (dist > 11f) { mvx = sx; mvz = sz; }
                        else if (dist < 7f) { mvx = -ux * 0.7f; mvz = -uz * 0.7f; }
                        timer[i] -= dt;
                        if (timer[i] <= 0f)
                        {
                            timer[i] = 6f;
                            if (aliveCount < MaxAlive)
                                for (int s = 0; s < 4; s++)
                                {
                                    float ang = Rand() * MathF.Tau;
                                    float nx = x + MathF.Cos(ang) * 1.6f, nz = z + MathF.Sin(ang) * 1.6f;
                                    if (!BlockedAt(nx, nz)) Spawn(0, nx, nz, SpawnHpMul, SpawnDmgMul, 1f, 0, 1f);
                                }
                            Ev(EV_HEAL, x, z, 2.2f, 1, 0);
                        }
                        break;
                    case 5: // roteirizado (chefe)
                        if (hasTgt[i])
                        {
                            float gx = tgtX[i] - x, gz = tgtZ[i] - z; float gl = MathF.Sqrt(gx * gx + gz * gz);
                            if (gl > 0.3f) { mvx = gx / gl; mvz = gz / gl; }
                        }
                        else if (dist > rad[i] + pr + 0.3f) { mvx = sx; mvz = sz; }
                        break;
                    case 7: // estouro em linha reta
                        mvx = dirX[i]; mvz = dirZ[i];
                        timer[i] -= dt;
                        if (timer[i] <= 0f || MathF.Abs(x) > half + 1f || MathF.Abs(z) > half + 1f) { Remove(i); continue; }
                        break;
                }
            }

            float vx = mvx * speed, vz = mvz * speed;

            // separação local via spatial hash
            if (b != 6 && b != 7)
            {
                int hcx = (int)((x + 64f) / HCell), hcz = (int)((z + 64f) / HCell);
                float sepx = 0f, sepz = 0f; int checks = 0;
                for (int oz = -1; oz <= 1 && checks < 10; oz++)
                {
                    int zz = hcz + oz; if (zz < 0 || zz >= hw) continue;
                    for (int ox = -1; ox <= 1 && checks < 10; ox++)
                    {
                        int xx = hcx + ox; if (xx < 0 || xx >= hw) continue;
                        int c = zz * hw + xx;
                        for (int k = hStart[c], e = hStart[c + 1]; k < e && checks < 10; k++)
                        {
                            int j = hItems[k];
                            if (j == i || !alive[j]) continue;
                            if (rad[j] < rad[i] * 0.55f) continue;   // os grandes ignoram os pequenos
                            float ex = x - px[j], ez = z - pz[j]; float rr = rad[i] + rad[j];
                            float d2 = ex * ex + ez * ez;
                            if (d2 >= rr * rr || d2 < 1e-6f) continue;
                            float d = MathF.Sqrt(d2); float push = (rr - d) / rr;
                            sepx += ex / d * push; sepz += ez / d * push; checks++;
                        }
                    }
                }
                vx += sepx * 5.5f; vz += sepz * 5.5f;
            }

            // knockback
            if (kx[i] != 0f || kz[i] != 0f)
            {
                vx += kx[i]; vz += kz[i];
                float damp = MathF.Max(0f, 1f - 9f * dt);
                kx[i] *= damp; kz[i] *= damp;
                if (MathF.Abs(kx[i]) + MathF.Abs(kz[i]) < 0.05f) { kx[i] = 0f; kz[i] = 0f; }
            }

            if (frozen) { vx = 0f; vz = 0f; }
            moved[i] = (vx * vx + vz * vz) > 0.25f;
            // orientação suave: olha para onde anda; parado, olha para o jogador
            if (!frozen && b != 6)
            {
                float wx = mvx, wz = mvz;
                if (wx * wx + wz * wz < 0.01f || b == 1 || b == 2 || b == 4) { wx = ux; wz = uz; }
                float k = MathF.Min(1f, 9f * dt);
                float nfx = faceX[i] + (wx - faceX[i]) * k, nfz = faceZ[i] + (wz - faceZ[i]) * k;
                float nl = MathF.Sqrt(nfx * nfx + nfz * nfz);
                if (nl > 0.001f) { faceX[i] = nfx / nl; faceZ[i] = nfz / nl; }
                if (moved[i]) animPh[i] += dt * tAnimRate[etype[i]] * (chillT[i] > 0f ? 0.65f : 1f);
                else if (b == 6 || tAnimRate[etype[i]] < 0.01f) animPh[i] += dt * 0.6f;
            }

            // integra com colisão na grade
            float nx2 = x + vx * dt, nz2 = z + vz * dt;
            if (b != 7)
            {
                if (BlockedAt(nx2, z)) nx2 = x;
                if (BlockedAt(nx2, nz2)) nz2 = z;
                float lim = half - rad[i];
                if (nx2 < -lim) nx2 = -lim; else if (nx2 > lim) nx2 = lim;
                if (nz2 < -lim) nz2 = -lim; else if (nz2 > lim) nz2 = lim;
                if (ArenaRadius < 200f)
                {
                    float rl = MathF.Sqrt(nx2 * nx2 + nz2 * nz2); float ar = ArenaRadius - rad[i];
                    if (rl > ar && rl > 0.01f) { nx2 *= ar / rl; nz2 *= ar / rl; }
                }
            }
            // não atravessa o jogador + ataque de contato
            float pdx = nx2 - plx, pdz = nz2 - plz; float pd2 = pdx * pdx + pdz * pdz; float minD = rad[i] + pr;
            if (b != 6 && pd2 < (minD + 0.12f) * (minD + 0.12f))
            {
                float pd = MathF.Sqrt(pd2);
                if (pd < minD && pd > 0.001f && b != 7) { nx2 = plx + pdx / pd * minD; nz2 = plz + pdz / pd * minD; }
                if (atkCd[i] <= 0f && dmg[i] > 0f && b != 3 && !frozen && spawnT[i] <= 0f)
                {
                    atkCd[i] = 0.9f;
                    Ev(EV_PLAYER_HIT, dmg[i], 0, x, z, 0);
                }
            }
            px[i] = nx2; pz[i] = nz2;
        }
    }

    void HealAround(int src, float r, float frac)
    {
        float x = px[src], z = pz[src]; float r2 = r * r;
        int c0x = (int)((x - r + 64f) / HCell), c1x = (int)((x + r + 64f) / HCell);
        int c0z = (int)((z - r + 64f) / HCell), c1z = (int)((z + r + 64f) / HCell);
        if (c0x < 0) c0x = 0; if (c0z < 0) c0z = 0; if (c1x >= hw) c1x = hw - 1; if (c1z >= hw) c1z = hw - 1;
        for (int zz = c0z; zz <= c1z; zz++)
            for (int xx = c0x; xx <= c1x; xx++)
            {
                int c = zz * hw + xx;
                for (int k = hStart[c], e = hStart[c + 1]; k < e; k++)
                {
                    int j = hItems[k]; if (!alive[j] || etype[j] == 7) continue;
                    float ex = px[j] - x, ez = pz[j] - z; if (ex * ex + ez * ez > r2) continue;
                    if (hp[j] < maxHp[j]) hp[j] = MathF.Min(maxHp[j], hp[j] + maxHp[j] * frac);
                }
            }
    }

    // ================================================================== render
    static float[] Ensure(MultiMesh mm, float[] buf, int need, int stride = 16)
    {
        int cap = mm.InstanceCount;
        if (buf == null || need > cap || buf.Length != cap * stride)
        {
            int n = Math.Max(64, cap);
            while (n < need) n *= 2;
            mm.InstanceCount = n;
            buf = new float[n * stride];
        }
        return buf;
    }

    /// <summary>Instância com rotação (frente = +Z local apontando para (fx, fz)), cor e dados custom.</summary>
    static void PutRot(float[] b, int o, float sx, float sy, float sz, float fx, float fz, float x, float y, float z,
        float r, float g, float bl, float c0, float c1)
    {
        b[o] = fz * sx; b[o + 1] = 0; b[o + 2] = fx * sz; b[o + 3] = x;
        b[o + 4] = 0; b[o + 5] = sy; b[o + 6] = 0; b[o + 7] = y;
        b[o + 8] = -fx * sx; b[o + 9] = 0; b[o + 10] = fz * sz; b[o + 11] = z;
        b[o + 12] = r; b[o + 13] = g; b[o + 14] = bl; b[o + 15] = 1f;
        b[o + 16] = c0; b[o + 17] = c1; b[o + 18] = 0f; b[o + 19] = 0f;
    }

    static void Put(float[] b, int o, float sx, float sy, float sz, float x, float y, float z, float r, float g, float bl, float a)
    {
        b[o] = sx; b[o + 1] = 0; b[o + 2] = 0; b[o + 3] = x;
        b[o + 4] = 0; b[o + 5] = sy; b[o + 6] = 0; b[o + 7] = y;
        b[o + 8] = 0; b[o + 9] = 0; b[o + 10] = sz; b[o + 11] = z;
        b[o + 12] = r; b[o + 13] = g; b[o + 14] = bl; b[o + 15] = a;
    }

    static readonly Color[] DmgCol = {
        new Color(0.95f, 0.95f, 0.95f), new Color(1f, 0.55f, 0.15f), new Color(0.35f, 0.9f, 1f), new Color(1f, 0.92f, 0.3f), new Color(0.72f, 0.35f, 0.95f)
    };

    void WriteBuffers()
    {
        // ---- inimigos + morrendo: um buffer por tipo
        float t = (float)time;
        Array.Clear(cntType, 0, MaxTypes);
        for (int a = 0; a < aliveCount; a++) cntType[etype[aliveIdx[a]]]++;
        for (int d = 0; d < dyCount; d++) cntType[dyType[d]]++;
        for (int ty = 0; ty < MaxTypes; ty++)
        {
            offType[ty] = 0;
            if (cntType[ty] == 0) { if (mmType[ty] != null) mmType[ty].VisibleInstanceCount = 0; continue; }
            bufType[ty] = Ensure(TypeMM(ty), bufType[ty], cntType[ty], EStride);
        }
        for (int a = 0; a < aliveCount; a++)
        {
            int i = aliveIdx[a];
            int ty = etype[i];
            Color c = tColor[ty];
            float r = c.R, g = c.G, b = c.B;
            int fl = flags[i];
            if (ty < 6 || ty == 9) { r *= 0.45f + 0.55f * Tint.R; g *= 0.45f + 0.55f * Tint.G; b *= 0.45f + 0.55f * Tint.B; }
            if ((fl & F_PROTECTED) != 0) { r = r * 0.5f + 0.1f; g = g * 0.5f + 0.4f; b = b * 0.5f + 0.4f; }
            if (burnT[i] > 0f) { r = r * 0.6f + 0.5f; g = g * 0.7f + 0.12f; b *= 0.6f; }
            if (poisonT[i] > 0f) { r = r * 0.6f + 0.25f; g = g * 0.6f + 0.45f; b = b * 0.5f + 0.1f; }
            if (chillT[i] > 0f) { r *= 0.6f; g = g * 0.7f + 0.2f; b = b * 0.6f + 0.5f; }
            if (freezeT[i] > 0f) { r = 0.55f; g = 0.85f; b = 1.2f; }
            if (shockT[i] > 0f) { r = r * 0.8f + 0.25f; g = g * 0.8f + 0.25f; }
            if (markT[i] > 0f) { r = r * 0.6f + 0.35f; b = b * 0.6f + 0.5f; }
            if (shield[i] > 0f) { r = r * 0.6f + 0.25f; g = g * 0.6f + 0.35f; b = b * 0.6f + 0.45f; }
            float fla = flash[i] > 0f ? 1f : 0f;
            float sc = spawnT[i] > 0f ? 1f - spawnT[i] / 0.35f * 0.8f : 1f;
            float[] buf = bufType[ty];
            int o = offType[ty]; offType[ty] += EStride;
            if (tModel[ty])
            {
                float s2 = hgt[i] * tModelScale[ty] * sc;
                PutRot(buf, o, s2, s2, s2, faceX[i], faceZ[i], px[i], 0f, pz[i], r, g, b, animPh[i], fla);
            }
            else
            {
                if (fla > 0f) { r = 1f; g = 1f; b = 1f; }
                float bob = moved[i] ? MathF.Abs(MathF.Sin(t * 9f + i * 1.7f)) * 0.1f * hgt[i] : 0f;
                float h = hgt[i] * sc;
                PutRot(buf, o, rad[i] * 2f * sc, h, rad[i] * 2f * sc, 0f, 1f, px[i], h * 0.5f + bob, pz[i], r, g, b, 0f, 0f);
            }
        }
        for (int d = 0; d < dyCount; d++)
        {
            int ty = dyType[d];
            float k = dyT[d] / 0.18f;
            float[] buf = bufType[ty];
            int o = offType[ty]; offType[ty] += EStride;
            if (tModel[ty])
            {
                float s2 = dyH[d] * tModelScale[ty];
                PutRot(buf, o, s2 * (1f + (1f - k) * 0.35f), s2 * k, s2 * (1f + (1f - k) * 0.35f), dyFx[d], dyFz[d], dyX[d], 0f, dyZ[d], 1f, 1f, 1f, dyPh[d], 1f);
            }
            else
            {
                float h = dyH[d] * k;
                float w = dyR[d] * 2f * (1f + (1f - k) * 0.5f);
                PutRot(buf, o, w, h, w, 0f, 1f, dyX[d], h * 0.5f, dyZ[d], 1f, 1f, 1f, 0f, 0f);
            }
        }
        for (int ty = 0; ty < MaxTypes; ty++)
        {
            if (cntType[ty] == 0) continue;
            mmType[ty].VisibleInstanceCount = cntType[ty];
            mmType[ty].Buffer = bufType[ty];
        }
        int o2;

        // ---- projéteis
        bufProj = Ensure(mmProj, bufProj, projCount);
        o2 = 0;
        for (int j = 0; j < projCount; j++)
        {
            Color c = jHostile[j] ? new Color(1f, 0.15f, 0.2f) : DmgCol[jSpec[j].Type % 5];
            float s = jRad[j] * 2f;
            Put(bufProj, o2, s, s, s, jx[j], jHostile[j] ? 0.9f : 1.0f, jz[j], c.R, c.G, c.B, 1f);
            o2 += 16;
        }
        mmProj.VisibleInstanceCount = projCount;
        if (projCount > 0) mmProj.Buffer = bufProj;

        // ---- coletáveis
        bufPick = Ensure(mmPick, bufPick, pickCount);
        int beams = 0;
        o2 = 0;
        for (int c = 0; c < pickCount; c++)
        {
            float s = cSize[c];
            float y = 0.35f + MathF.Sin(t * 3f + c) * 0.08f;
            Put(bufPick, o2, s, s, s, cx[c], y, cz[c], cCol[c].R, cCol[c].G, cCol[c].B, 1f);
            o2 += 16;
            if (cBeam[c]) beams++;
        }
        mmPick.VisibleInstanceCount = pickCount;
        if (pickCount > 0) mmPick.Buffer = bufPick;

        bufBeam = Ensure(mmBeam, bufBeam, beams);
        o2 = 0;
        for (int c = 0; c < pickCount; c++)
        {
            if (!cBeam[c]) continue;
            Put(bufBeam, o2, 1f, 1f, 1f, cx[c], 3.5f, cz[c], cCol[c].R, cCol[c].G, cCol[c].B, 0.55f);
            o2 += 16;
        }
        mmBeam.VisibleInstanceCount = beams;
        if (beams > 0) mmBeam.Buffer = bufBeam;
    }
}
