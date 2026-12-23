# Haunted House — Arquitetura Técnica (Roblox / Luau / Rojo)

Este documento define a arquitetura técnica de software para o **MVP** de *Haunted House*, conectando as mecânicas de [Mechanics.md](./Mechanics.md) e o gerador de [MansionGeneration.md](./MansionGeneration.md) à estrutura Rojo/Luau do projeto ([default.project.json](../default.project.json)).

---

## 1. Princípios Arquiteturais

1. **Server-Authoritative:** Toda regra crítica (sorteio de times, geração da mansão, cálculo de medo/isolamento, Energia Fantasmagórica, cooldowns, atordoamento, progresso das estações e integridade da Relíquia) é decidida e validada no **Servidor**. O Cliente apenas envia intenções e renderiza VFX, SFX, HUD e animações.
2. **Luau Estrito (`--!strict`) e Zero Dependências Pesadas:** Módulos nativos sem frameworks externos complexos. Organização em **Services** (servidor) e **Controllers** (cliente) com ciclo de vida explícito de 2 passos: `Init()` (cria estado interno e referências) → `Start()` (conecta eventos e loops).
3. **Estado Contínuo via Attributes, Eventos Pontuais via RemoteEvents:**
   * Dados que mudam com frequência ou precisam ser lidos a qualquer momento (timer, medo, energia, calor da arma, integridade da Relíquia) são replicados via **Attributes** (em `ReplicatedStorage.MatchState`, nos `Player`s e nas instâncias da mansão).
   * **`RemoteEvents`** ficam restritos a comandos do jogador (C→S) e gatilhos pontuais de VFX/SFX/alertas (S→C).
4. **Suporte Multiplataforma Nativo (PC, Mobile, Console):** Interações de mundo (iniciar Estação de Investigação e resgatar colega desmaiado) usam `ProximityPrompt` nativo do Roblox, com validação server-side automática de distância e UI adaptada a toque/controle.
5. **Testável Sozinho desde o Dia 1 (`DevMode`):** O servidor suporta iniciar rodadas com `1` jogador no Roblox Studio, forçar papel (`Human` ou `Poltergeist`) e gerar salas *greybox* por código caso `ServerStorage/RoomTemplates` ainda esteja vazio.

---

## 2. Estrutura de Pastas (`src/`)

Mantém o mapeamento atual de [default.project.json](../default.project.json) (`src/shared → ReplicatedStorage.Shared`, `src/server → ServerScriptService.Server`, `src/client → StarterPlayerScripts.Client`):

```text
src/
├── shared/
│   ├── GameConfig.luau              -- Constantes de balanceamento (Mechanics + Mansion + DevMode)
│   ├── Constants.luau               -- Nomes de CollisionGroups, Tags e Attributes
│   ├── Types.luau                   -- Tipos Luau --!strict compartilhados
│   └── Remotes.luau                 -- Registro único e tipado dos RemoteEvents
│
├── server/
│   ├── init.server.luau             -- Bootstrapper: configura PhysicsService, Remotes e inicia Services
│   └── Services/
│       ├── MatchService.luau        -- Máquina de estados da partida, sorteio 3v1, timer e vitória
│       ├── MansionService.luau      -- Gerador modular 5x5 + construtor Greybox/Templates + limpeza
│       ├── RoleService.luau         -- Setup de personagem por papel, CollisionGroups, velocidade e invisibilidade
│       ├── FearService.luau         -- Medo, isolamento, recuperação de calma, desmaio, resgate e eliminação
│       ├── PoltergeistService.luau  -- Energia Fantasmagórica, exposição temporária, stun e Anti-Stuck
│       ├── TrapService.luau         -- Execução server-side das 6 armadilhas MVP
│       ├── WeaponService.luau       -- Validação do feixe da Arma Não Letal, calor, stun, porta e Relíquia
│       └── MinigameService.luau     -- Sessões das 3 Estações de Investigação e desbloqueio da RelicSealDoor
│
└── client/
    ├── init.client.luau             -- Bootstrapper: aguarda Remotes/MatchState e inicia Controllers
    └── Controllers/
        ├── HudController.luau       -- Timer, Ato atual, estações, Barra de Medo/Energia e banner de vitória
        ├── RadarController.luau     -- Medidor PKE (níveis de interferência + direção da Relíquia no Ato 2+)
        ├── WeaponController.luau    -- Input da Arma Não Letal (PC/Mobile/Console), feixe visual e calor
        ├── PoltergeistController.luau -- Highlight de armadilhas próximas, ativação e HUD de estado Etéreo/Exposto
        ├── MinigameController.luau  -- UI dos 3 minigames rápidos (Disjuntor, Sintonia, Retrato/Engrenagens)
        ├── VfxAudioController.luau  -- Efeitos das 6 armadilhas, reações cômicas Scooby-Doo e música dinâmica
        └── SpectatorController.luau -- Câmera de espectador entre humanos vivos após eliminação
```

---

## 3. Máquina de Estados da Partida (`MatchService`)

```mermaid
stateDiagram-v2
    [*] --> Lobby
    Lobby --> Generating : Jogadores >= MinPlayers + Countdown (10s)
    Generating --> Intro : Mansão montada + Spawns prontos
    Intro --> Playing : 5s (Papéis exibidos)

    state Playing {
        [*] --> Act1_Investigation
        Act1_Investigation --> Act2_Invasion : 3/3 Estações concluídas
        Act2_Invasion --> Act3_Climax : 1º dano na Relíquia
    }

    Playing --> RoundOver : Relíquia = 0% (Humanos)\nou 0 Humanos ativos (Poltergeist)\nou Timer = 0 (Poltergeist)
    RoundOver --> Lobby : 8s (Limpa mansão e teleporta ao Lobby)
```

### Regras de Sorteio & Desconexão
* **Sorteio 3v1 Justo:** Cada jogador acumula um peso de prioridade (`PoltergeistWeight`) enquanto joga como Humano; quem foi Poltergeist recentemente volta para o fim da fila, garantindo rodízio justo entre rodadas.
* **Desconexão (`PlayerRemoving`) durante `Playing`:**
  * Se o **Poltergeist** desconectar → encerra imediatamente para `RoundOver` com vitória dos Humanos (anúncio explicando que o fantasma abandonou a mansão).
  * Se um **Humano** desconectar → é removido da lista de humanos ativos; se restarem `0` humanos ativos, encerra imediatamente com vitória do Poltergeist.

---

## 4. Estado Replicado (Attributes & Hierarquia em Runtime)

### 4.1 `ReplicatedStorage/MatchState` (Folder criado pelo servidor)
| Attribute | Tipo | Descrição |
| :--- | :---: | :--- |
| `Phase` | `string` | `"Lobby" \| "Generating" \| "Intro" \| "Playing" \| "RoundOver"` |
| `Act` | `number` | `1` (Investigação), `2` (Invasão), `3` (Clímax) |
| `TimeRemaining` | `number` | Segundos restantes na fase atual (atualizado a `1 Hz`) |
| `StationsCompleted` | `number` | `0` a `3` |
| `StationsRequired` | `number` | `3` |
| `RelicIntegrity` | `number` | `0` a `100` |
| `RelicUnlocked` | `boolean` | `true` ao completar `3/3` estações |
| `RelicPosition` | `Vector3` | Definido apenas quando `RelicUnlocked == true` (usado pela seta do Radar) |
| `Winner` | `string` | `"" \| "Humans" \| "Poltergeist"` |
| `Seed` | `number` | Seed da mansão atual (debug) |

### 4.2 Attributes por `Player` (gerenciados exclusivamente pelo Servidor)
| Attribute | Aplicável a | Tipo | Descrição |
| :--- | :---: | :---: | :--- |
| `Role` | Todos | `string` | `"None" \| "Human" \| "Poltergeist"` |
| `PlayerState` | Todos | `string` | `"Lobby" \| "Active" \| "Fainted" \| "Eliminated"` |
| `Fear` | Humano | `number` | `0` a `100` |
| `FaintCount` | Humano | `number` | `0`, `1` ou `2` |
| `PanicTimeLeft` | Humano | `number` | Contagem regressiva (`35 → 0`) quando `Fainted` |
| `IsolationTier` | Humano | `string` | `"Group" \| "Near" \| "Isolated"` (para ícone de alerta no HUD) |
| `RadarLevel` | Humano | `number` | `0` (sem sinal), `1` (fraco), `2` (médio), `3` (forte) — calculado no servidor a `4 Hz` |
| `WeaponHeat` | Humano | `number` | `0` a `100` (e `WeaponOverheated: boolean`) |
| `Energy` | Poltergeist | `number` | `0` a `100` |
| `PoltergeistState` | Poltergeist | `string` | `"Ethereal" \| "Exposed" \| "Stunned"` |
| `ExposureTimeLeft` | Poltergeist | `number` | Segundos restantes até voltar a ficar invisível |

> **Segurança do Radar:** O servidor calcula a distância entre o Poltergeist e cada humano a cada `0.25s` e replica **apenas o `RadarLevel` (`0..3`)** no `Player` correspondente — evitando acoplar o cliente à posição exata da entidade.

### 4.3 Hierarquia no `Workspace` em Runtime
```text
Workspace/
├── Lobby/                   -- Área de espera fixa (spawn padrão fora da partida)
└── CurrentMansion/          -- Criada em Generating e destruída em RoundOver
    ├── Rooms/               -- Instâncias dos cômodos (tag: MansionRoom)
    ├── WallsAndDoors/       -- Paredes externas, internas, portas (tag: SealableDoor) e RelicSealDoor
    ├── Stations/            -- 3 Estações de Investigação (tag: InvestigationStation)
    ├── Traps/               -- Instâncias de armadilhas (tag: TrapInstance)
    └── CursedRelic          -- Relíquia Amaldiçoada (tag: CursedRelic)
```

---

## 5. Contrato de Rede (`ReplicatedStorage/Remotes`)

Todos os `RemoteEvents` são criados pelo servidor na inicialização via `Shared/Remotes.luau`:

### Cliente → Servidor (Intenções)
| RemoteEvent | Payload | Validação Server-Side |
| :--- | :--- | :--- |
| `WeaponFireState` | `{ isFiring: boolean, aimDirection: Vector3 }` | Verifica `Role == "Human"`, `PlayerState == "Active"`, não superaquecido e normaliza `aimDirection`. O servidor calcula a origem a partir do personagem do jogador e faz o `Workspace:Raycast` autoritativo. |
| `ActivateTrap` | `{ trapId: string }` | Verifica `Role == "Poltergeist"`, `PoltergeistState ~= "Stunned"`, armadilha existe, fora de cooldown, energia suficiente e distância `<= 35 studs`. |
| `MinigameAction` | `{ action: "StepSuccess" \| "StepFail" \| "Cancel", stationId: string }` | Verifica sessão ativa do jogador naquela estação, distância `<= 12 studs`, intervalo mínimo anti-cheat entre passos (`>= 0.25s`) e atualiza progresso. |

*(Início de minigame e resgate de colega desmaiado são acionados por **`ProximityPrompt.Triggered` diretamente no servidor**, sem necessidade de `RemoteEvent` extra.)*

### Servidor → Cliente (Feedback & Apresentação)
| RemoteEvent | Destinatário | Payload | Uso no Cliente |
| :--- | :---: | :--- | :--- |
| `TrapTriggered` | Todos | `{ trapId: string, trapType: TrapType, roomId: string, position: Vector3 }` | Dispara VFX/SFX da armadilha (estática da TV, luzes piscando, careta, poça, apagão). |
| `HumanScared` | Todos | `{ targetUserId: number, fearDelta: number, isIsolated: boolean }` | Toca animação/SFX cômico *Scooby-Doo* de susto e flash sutil na tela do alvo. |
| `BeamVisualUpdate` | Todos | `{ shooterUserId: number, active: boolean, hitPosition: Vector3?, targetType: string }` | Renderiza o feixe da Arma Não Letal e faíscas de impacto (Poltergeist, Porta ou Relíquia). |
| `MinigameOpened` | 1 Humano | `{ stationId: string, minigameType: MinigameType, currentStep: number, totalSteps: number }` | Abre a UI do minigame correspondente no cliente. |
| `PoltergeistAlert` | Poltergeist | `{ position: Vector3, reason: "MinigameFail" \| "RelicUnderAttack" \| "StationComplete" }` | Exibe ping temporário de ícone/som através das paredes. |
| `RoundAnnouncement` | Todos | `{ kind: string, text: string }` | Banners rápidos de transição de Ato, desmaio, resgate, fuga definitiva e vitória. |

---

## 6. Fluxos Críticos (Loops de Tick no Servidor)

Para manter desempenho excelente e código previsível, o servidor usa **dois cadenciamentos claros** em `RunService.Heartbeat`:

1. **Tick Rápido (`0.1s` / `10 Hz`):**
   * `WeaponService`: processa feixes ativos, calor/resfriamento, acúmulo de atordoamento no Poltergeist (`1.2s`), quebra de `Porta Selada` (`2.0s`) e dano contínuo na `Relíquia Amaldiçoada`.
   * `PoltergeistService`: regenera `Energy`, decrementa `ExposureTimeLeft` / `StunTimeLeft` e transita `Exposed → Ethereal` quando o timer zera.
2. **Tick Moderado (`0.25s` / `4 Hz`):**
   * `FearService`: recalcula `IsolationTier` (`Group`/`Near`/`Isolated`), aplica recuperação de calma em grupo/luz e avança o `PanicTimeLeft` (`35s`) de humanos desmaiados.
   * `Radar` (em `RoleService` ou `FearService`): atualiza o `RadarLevel` (`0..3`) de cada humano ativo.
   * `TrapService`: checa expiração de `Porta Selada`, `Apagão Localizado`, `Poça de Ectoplasma` e aplica lentidão em humanos sobre poças ativas.
3. **Tick Lento (`1.0s` / `1 Hz`):**
   * `MatchService`: decrementa `TimeRemaining` e checa timeout de 300s.

---

## 7. Modo de Desenvolvimento (`DevMode`) & Fallback Greybox

Para acelerar a Fase 2 sem depender de 4 contas abertas ou assets prontos no Studio:

* **`GameConfig.DevMode`:**
  * `Enabled = true` (desligar antes de publicar): permite iniciar a partida com `MinPlayers = 1`.
  * `ForcedRole = nil | "Human" | "Poltergeist"`: facilita testar ambos os lados rapidamente no Play Solo do Roblox Studio.
  * `SpawnDummyTarget = true`: opcionalmente instancia um boneco dummy (Humano ou Poltergeist visível) para testar Arma Não Letal, Medo e Resgate sozinho.
* **Construtor Greybox Programático em `MansionService`:**
  * Se `ServerStorage/RoomTemplates` ainda não contiver um template para determinado cômodo, `MansionService` gera automaticamente um **modelo Greybox `32 × 32 × 16 studs`** com chão, teto, `SafeCenter`, `StationSlots`, `TrapSlots` e etiquetas coloridas por cômodo — permitindo testar o jogo inteiro em código antes de modelar os cenários vitorianos no Studio!

---

## 8. Mapa de Implementação (Milestones M1 → M4)

| Milestone | Módulos Implementados | Critério de Pronto (Playtest no Studio) |
| :--- | :--- | :--- |
| **M1 — Loop & Times** | `GameConfig`, `Constants`, `Types`, `Remotes`, `MatchService`, `RoleService`, `HudController` | Entra no Lobby, faz countdown, sorteia papéis (inclusive em `DevMode`), roda timer de 5 min e retorna ao Lobby ao encerrar. |
| **M2 — Mansão Modular** | `MansionService` (algoritmo 5×5 + Greybox + `PhysicsService` + Anti-Stuck) | Cada rodada gera uma mansão diferente com 9–11 salas, loops, `RelicRoom` no ponto mais fundo; Poltergeist Etéreo atravessa paredes internas mas não sai do mapa. |
| **M3 — Core 3v1** | `FearService`, `PoltergeistService`, `TrapService`, `WeaponService`, `RadarController`, `WeaponController`, `PoltergeistController`, `VfxAudioController`, `SpectatorController` | Poltergeist usa energia para ativar as 6 armadilhas, fica visível e pode ser atordoado pela Arma Não Letal; Humanos têm Radar, Barra de Medo com isolamento, desmaio e resgate cooperativo. |
| **M4 — Minigames & Clímax** | `MinigameService`, `MinigameController` + destruição da Relíquia em `WeaponService` | Completar 3 minigames abre a `RelicSealDoor`, Radar aponta a Relíquia e destruir a Relíquia encerra a partida com vitória dos Humanos (loop completo de 5 min jogável!). |
