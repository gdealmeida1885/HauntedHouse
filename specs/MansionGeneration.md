# Haunted House — Geração Modular da Mansão (MVP)

Este documento define o sistema de geração procedural/modular do mapa **Mansão Vitoriana** para o **MVP**, garantindo que o posicionamento dos cômodos, as Estações de Investigação e a **Relíquia Amaldiçoada** mudem a cada rodada, mantendo compatibilidade total com as mecânicas de [Mechanics.md](./Mechanics.md).

---

## 1. Premissas de Design

1. **Grid 2D de 1 Andar no MVP:** Todas as salas ficam no mesmo plano horizontal. Isso elimina bugs de escadas/sobreposição vertical, simplifica o Radar Sobrenatural e mantém a navegação intuitiva em partidas rápidas de 5 minutos. *(Suporte a 2º andar/porão pode ser adicionado pós-MVP via peça "Escada" conectando dois grids.)*
2. **Um Template por Cômodo (Faces Dinâmicas):** Em vez de modelar variações para cada combinação de portas, cada sala tem **1 único template** e o gerador instancia automaticamente nas 4 bordas: **Porta**, **Parede Interna** ou **Parede Externa**.
3. **Topologia com Profundidade + Loops *Scooby-Doo*:** O layout sempre tem um caminho profundo até a **Relíquia Amaldiçoada**, ramificações laterais (para dividir o time nas 3 estações) e **1 a 2 loops** entre salas comuns para permitir perseguições e fugas sem becos frustrantes.
4. **Limites Seguros para o Poltergeist:** O sistema de colisão garante que o Poltergeist atravesse paredes internas e portas enquanto **Etéreo**, mas **nunca** escape pelos limites externos, chão ou teto da mansão.

---

## 2. Métricas Espaciais (Alinhadas ao Balanceamento)

| Parâmetro | Valor MVP | Alinhamento com `Mechanics.md` |
| :--- | :---: | :--- |
| **Tamanho da Célula (Cômodo)** | `32 × 32 studs` | A `16 studs/s`, um humano atravessa 1 cômodo em `2s`. |
| **Altura Interna (Pé-Direito)** | `16 studs` | Espaço confortável para câmera em 3ª pessoa e lustres. |
| **Espessura de Parede** | `2 studs` | Compacta para o Poltergeist atravessar sem demora. |
| **Grid Máximo** | `5 × 5` células (`160 × 160 studs`) | Compacto, denso e sem caminhadas vazias. |
| **Quantidade de Salas por Rodada** | `10` salas (`Min: 9`, `Max: 11`) | Equilibra exploração de 5 min e alta frequência de encontros. |
| **Profundidade Mínima da Relíquia** | `>= 4` passos do Hall | Garante sensação de avançar "fundo na mansão". |

* **Encaixe com os raios de gameplay:**
  * `GroupRadius (18 studs)` ≈ mesmo cômodo.
  * `NearRadius (40 studs)` ≈ cômodo adjacente.
  * `Isolated (> 40 studs)` ≈ 2 ou mais cômodos de distância.
  * `TrapActivationRange (35 studs)` ≈ mesmo cômodo ou adjacente através de uma parede interna.

---

## 3. Algoritmo de Geração da Planta (Server-Side)

Cada rodada gera uma `seed` inteira (ex.: `os.clock()` / `Random.new(seed)`) salva nos logs para facilitar debug e reprodução de bugs.

### Passo a Passo
1. **Inicializar Grid `5 × 5`** (coordenadas `(x, z)` de `1` a `5`).
2. **Posicionar Raiz (`EntranceHall`):** Fixado em `(3, 1)` (borda frontal), com `depth = 0`.
3. **Expansão da Árvore (*Growing Tree*):**
   * Mantém uma lista `frontier` começando com `(3, 1)`.
   * Repete até atingir `TargetRooms` (`10` células):
     * **65% das vezes:** escolhe a **última célula adicionada** (incentiva profundidade).
     * **35% das vezes:** escolhe uma **célula aleatória** da `frontier` (cria ramificações para espalhar objetivos).
     * Tenta expandir para um vizinho ortogonal (`N, S, L, O`) livre dentro do grid `5 × 5`. Se não houver vizinho livre, remove a célula da `frontier`.
     * Registra uma **aresta de passagem (Porta)** entre a célula pai e a nova célula.
4. **Cálculo de Profundidade (BFS):**
   * Executa busca em largura (BFS) a partir de `(3, 1)` calculando `depth` (distância em portas) para cada célula.
   * **Validação:** Se `maxDepth < 4`, descarta e tenta novamente com a próxima seed (limite de `10` tentativas).
5. **Definir Sala da Relíquia (`RelicRoom`):**
   * Seleciona entre as células com **maior `depth`**, priorizando uma **folha** (grau 1 — apenas 1 conexão de porta).
   * Essa única porta recebe a tag **`RelicSealDoor`**: começa selada no Ato 1 e se abre automaticamente quando as 3 Estações de Investigação são concluídas.
6. **Criar Loops *Scooby-Doo* (`2` conexões extras):**
   * Lista todos os pares de células adjacentes que **ainda não têm porta entre si** e onde **nenhuma das duas é a `RelicRoom`**.
   * Abre até **`2` portas extras** aleatórias entre esses pares, criando rotas circulares de perseguição e fuga sem comprometer o isolamento da `RelicRoom`.
7. **Atribuir Temas dos Cômodos:**
   * `(3, 1)` → `EntranceHall`.
   * Sala mais profunda → `RelicRoom`.
   * Demais ~8 células → sorteadas sem repetição do pool vitoriano (Seção 4).

### Exemplo Visual de Planta Gerada (`5 × 5`)

```text
         Col 1     Col 2     Col 3     Col 4     Col 5
Row 5  [       ] [       ] [Relic  ] [       ] [       ]  ← depth 5 (entrada única selada)
                               |
Row 4  [       ] [Quarto ]=[Escrit.] [       ] [       ]  ← Estação #3 no Quarto
                     |         |
Row 3  [       ] [Galeria]=[Jantar ]=[Cozinha] [       ]  ← Loop central + Estação #2 na Cozinha
                     |         |
Row 2  [       ] [Biblio ]=[Estar  ] [       ] [       ]  ← Estação #1 na Biblioteca
                               |
Row 1  [       ] [       ] [ Hall  ] [       ] [       ]  ← depth 0 (Spawn Humanos)
```
*(Legenda: `|` e `=` representam portas; paredes entre salas sem símbolo são **Paredes Internas** atravessáveis pelo Poltergeist; bordas externas são **Limites Externos** sólidos para todos.)*

---

## 4. Pool de Cômodos da Mansão Vitoriana (MVP)

No MVP, `10` templates simples (começando em *greybox* na Fase 2) já garantem que nenhuma sala se repita dentro da mesma rodada:

| # | TemplateId | Papel | Armadilhas Típicas nos Slots | Estação de Investigação? |
| :-: | :--- | :--- | :--- | :---: |
| 1 | `EntranceHall` | Spawn dos 3 Humanos (Zona Segura) | **Nenhuma** (0 armadilhas de susto) | Não |
| 2 | `RelicRoom` | Sala Profunda (Relíquia + Spawn Poltergeist) | Surto de Luzes, Móvel Possuído, Apagão | Não |
| 3 | `LivingRoom` | Sala comum (Sala de Estar) | TV Assombrada, Apagão, Móvel Possuído | Sim |
| 4 | `Library` | Sala comum (Biblioteca) | Móvel Possuído, Apagão, Surto de Luzes | Sim |
| 5 | `Kitchen` | Sala comum (Cozinha Antiga) | Móvel Possuído, Apagão, Poça/Tapete | Sim |
| 6 | `DiningRoom` | Sala comum (Sala de Jantar) | Surto de Luzes, Apagão, Poça/Tapete | Sim |
| 7 | `Study` | Sala comum (Escritório) | TV Assombrada, Móvel Possuído, Apagão | Sim |
| 8 | `GuestBedroom` | Sala comum (Quarto de Hóspedes) | TV Assombrada, Surto de Luzes, Apagão | Sim |
| 9 | `PortraitGallery` | Sala/Corredor (Galeria de Retratos) | Móvel Possuído, Poça/Tapete, Apagão | Sim |
| 10 | `Conservatory` | Sala comum (Jardim de Inverno) | Surto de Luzes, Apagão, Móvel Possuído | Sim |

---

## 5. Sistema de Faces, Paredes & Portas (Sem Duplicação)

Cada célula `(x, z)` possui 4 faces (`North`, `South`, `East`, `West`). Para evitar duas paredes/portas sobrepostas entre duas células vizinhas, o gerador avalia cada **aresta compartilhada apenas uma vez**:

| Situação da Face | Peça Instanciada | `CollisionGroup` | Observação |
| :--- | :--- | :--- | :--- |
| **Sem célula vizinha** (borda do mapa) | `Wall_External` | `ExternalBoundary` | Sólida para **Humanos e Poltergeist** (mesmo Etéreo). |
| **Vizinho existe, SEM passagem** | `Wall_Internal` | `InternalWall` | Bloqueia Humanos; **Poltergeist Etéreo atravessa**. |
| **Vizinho existe, COM passagem** | `Wall_Doorway` + `Door` | Moldura: `InternalWall` / Folha: `Door` | Elegível automaticamente para armadilha **Porta Selada**. |
| **Entrada única da `RelicRoom`** | `Wall_RelicDoorway` + `RelicSealDoor` | `InternalWall` / `RelicSeal` | Bloqueia Humanos até 3/3 Estações; **Poltergeist Etéreo atravessa** para sair da sala no início. |

* **Chão e Teto:** Cada célula possui `Floor` e `Ceiling` no grupo `ExternalBoundary`, criando um volume completamente fechado.

---

## 6. Matriz de Colisão (`PhysicsService`)

Configurada no servidor durante a inicialização da partida:

| `CollisionGroup` | `Human` | `PoltergeistEthereal` | `PoltergeistExposed` |
| :--- | :---: | :---: | :---: |
| **`ExternalBoundary`** *(paredes externas, chão, teto)* | Colide | **Colide** | Colide |
| **`InternalWall`** *(paredes internas e molduras)* | Colide | **Atravessa** | Colide |
| **`Door`** *(portas abertas/fechadas/seladas)* | Colide (se fechada) | **Atravessa** | Colide (se fechada) |
| **`RelicSeal`** *(barreira do Ato 1 na RelicRoom)* | Colide (Ato 1) | **Atravessa** | Colide (Ato 1) |
| **`RoomProp`** *(móveis, mesas, estantes)* | Colide | **Atravessa** | Colide |
| **`Human`** | Não colide* | Atravessa | Não colide |

*\*Humanos não colidem entre si (`Human × Human = false`) para evitar que colegas travem uns aos outros em portas estreitas durante fugas cômicas!*

### Rotina de Segurança (*Anti-Stuck*) do Poltergeist
Quando o Poltergeist muda de **Etéreo → Exposto** (ao ativar uma armadilha):
1. O servidor verifica se sua `HumanoidRootPart` está sobrepondo alguma `InternalWall`, `Door` ou `RoomProp` (`workspace:GetPartsInPart`).
2. Se houver sobreposição, desloca suavemente o Poltergeist em direção ao **centro válido (`SafeCenter`) da célula mais próxima** (1 passo de validação via raycast/clearance), garantindo que ele nunca fique preso dentro de uma parede ou estante.

---

## 7. Distribuição de Objetivos, Armadilhas & Spawns

### 7.1 Estações de Investigação (`3` por partida)
* Candidatas: todas as salas comuns (excluindo `EntranceHall` e `RelicRoom`).
* **Regra de Dispersão:**
  1. Escolhe a 1ª estação em uma sala de `depth >= 1`.
  2. Escolhe a 2ª e a 3ª maximizando a distância mínima no grafo em relação às estações já escolhidas (forçando espalhamento pela mansão).
* **Variedade Garantida:** Os 3 tipos de minigame de `Mechanics.md` (**Disjuntor**, **Sintonia** e **Retrato/Engrenagens**) aparecem **1 vez cada** por rodada, distribuídos aleatoriamente entre as 3 salas sorteadas.

### 7.2 Orçamento de Armadilhas por Rodada
Para manter a mansão rica em interações sem sobrecarregar visualmente:
* **Apagão Localizado:** `1` controlador por sala (exceto `EntranceHall`).
* **Armadilhas de Susto (`TV`, `Surto de Luzes`, `Móvel Possuído`):** `1` a `2` por sala (baseado nos `TrapSlots` do template; total alvo de **`10 a 14` armadilhas de susto** no mapa inteiro).
* **Poça de Ectoplasma / Tapete Escorregadio:** **`2 a 3`** instanciadas em salas/corredores com maior tráfego (grau `>= 2`, isto é, salas de passagem!).
* **Porta Selada:** Automática em todas as portas comuns geradas (tipicamente `8 a 10` portas).

### 7.3 Spawns Iniciais
* **Humanos (3):** Instanciados em `SpawnPoint_1..3` no `EntranceHall`, voltados para a primeira porta interna.
* **Poltergeist (1):** Instanciado em `PoltergeistSpawn` na `RelicRoom` (já no estado **Etéreo**), podendo atravessar a `RelicSealDoor` imediatamente para ir ao encontro dos humanos e preparar a primeira armadilha.

---

## 8. Convenção de Templates no Roblox Studio

Estrutura esperada em `ServerStorage` para que o código do gerador funcione identicamente no **Greybox (M2)** e com a **Arte Final (Fase 3)**:

```text
ServerStorage/
├── MapPieces/
│   ├── Wall_External          -- 32x16x2 studs (CollisionGroup: ExternalBoundary)
│   ├── Wall_Internal          -- 32x16x2 studs (CollisionGroup: InternalWall)
│   ├── Wall_Doorway           -- 32x16x2 studs com vão central (6x9 studs) + Door model
│   └── Wall_RelicDoorway      -- Igual à Doorway + efeito de selo ectoplasmático
├── RoomTemplates/
│   ├── EntranceHall           -- Model (PrimaryPart = FloorPivot em (0, 0, 0))
│   │   ├── Geometry/          -- Floor, Ceiling, Props internos
│   │   ├── SafeCenter         -- Part invisível no centro livre (usado no Anti-Stuck)
│   │   └── Spawns/            -- SpawnPoint_1, SpawnPoint_2, SpawnPoint_3
│   ├── RelicRoom
│   │   ├── Geometry/
│   │   ├── SafeCenter
│   │   ├── RelicSlot          -- Posição da Relíquia Amaldiçoada
│   │   ├── PoltergeistSpawn
│   │   └── TrapSlots/         -- Parts marcadoras com atributo AllowedTypes
│   ├── LivingRoom
│   │   ├── Geometry/
│   │   ├── SafeCenter
│   │   ├── StationSlots/      -- 1..2 marcadores possíveis para minigame
│   │   └── TrapSlots/         -- Marcadores com atributo AllowedTypes (ex: "TV,PossessedProp")
│   └── ... (demais cômodos)
└── InteractivePrefabs/
    ├── Relic                  -- Modelo da Relíquia Amaldiçoada
    ├── Stations/              -- BreakerBox, GhostRadio, PortraitGear
    └── Traps/                 -- HauntedTV, LightSurge, PossessedProp, OozeRug
```

### Tags do `CollectionService` Aplicadas pelo Gerador
Ao montar a mansão em `workspace.CurrentMansion`, o gerador aplica tags padronizadas para os sistemas de gameplay descobrirem tudo automaticamente:
* `MansionRoom` (com atributos `RoomId`, `GridX`, `GridZ`, `Depth`, `IsDark`)
* `TrapInstance` (com atributos `TrapId`, `TrapType`, `RoomId`, `CooldownEnd`)
* `SealableDoor` (com atributos `DoorId`, `IsSealed`, `SealEnd`)
* `InvestigationStation` (com atributos `StationId`, `MinigameType`, `Completed`)
* `CursedRelic` (com atributos `Integrity`, `IsUnlocked`)
