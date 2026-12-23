# Haunted House — Mecânicas & Balanceamento (MVP)

Este documento detalha as regras operacionais, sistemas de gameplay e valores iniciais de balanceamento para o **MVP** de *Haunted House*, seguindo os pilares definidos em [Core Concept.md](./Core%20Concept.md).

> **Nota sobre valores:** Todos os números abaixo são **chutes iniciais calibráveis** projetados para partidas de **5 minutos (300s)** no Roblox (base de movimento padrão: `16 studs/s`) e deverão ser centralizados em [GameConfig.luau](../src/shared/GameConfig.luau) para ajustes rápidos em playtest.

---

## 1. Visão Geral do Ritmo da Partida (300s)

| Fase | Janela Estimada | Objetivo Principal | Gatilho de Transição |
| :--- | :---: | :--- | :--- |
| **Ato 1 — Investigação** | `0:00 – 2:00` | Humanos completam **3 Estações de Investigação** (minigames) em cômodos diferentes; Poltergeist tenta separar e assustar. | 3/3 Estações concluídas. |
| **Ato 2 — Invasão** | `2:00 – 3:45` | O selo da sala mais profunda se abre e o Radar revela a direção geral da **Relíquia Amaldiçoada**; Poltergeist arma emboscadas no caminho. | Humanos entram na Sala da Relíquia e iniciam a destruição. |
| **Ato 3 — Clímax** | `3:45 – 5:00` | Humanos canalizam a **Arma Não Letal** para zerar a integridade da Relíquia; Poltergeist entra em *Último Fôlego* (+regeneração de energia). | Relíquia destruída (Vitória Humanos), todos os 3 eliminados ou tempo zerado (Vitória Poltergeist). |

---

## 2. Sistema de Medo, Desmaio & Resgate (Humanos)

No lugar de HP, cada humano possui uma **Barra de Medo** que vai de `0` a `100`.

### 2.1 Ganho de Medo e Multiplicador de Isolamento
Quando um humano é atingido por uma armadilha de susto, o medo aplicado segue a fórmula:

$$\text{Medo Aplicado} = \text{Medo Base} \times \text{Mult. de Isolamento} \times \text{Mult. de Ambiente}$$

| Condição de Proximidade (distância ao aliado ativo mais próximo) | Multiplicador | Intenção de Design |
| :--- | :---: | :--- |
| **Em Grupo** (`<= 18 studs`) | `0.6x` | Recompensa cooperação; exige muitos sustos para derrubar quem anda junto. |
| **Afastado** (`18 a 40 studs`) | `1.0x` | Valor padrão ao explorar cômodos adjacentes. |
| **Isolado** (`> 40 studs`) | `1.5x` | Pune severamente quem se perde ou é separado por armadilhas. |

* **Multiplicador de Ambiente (Escuridão):** Se o humano estiver em um cômodo sob efeito de **Apagão**, recebe `+25%` (`1.25x`) de medo adicional.
* **Reação Cômica (*Scooby-Doo*):** Ao sofrer um susto, o humano executa uma breve reação visual/sonora (`0.35s` de pulo/tremedeira com um leve impulso de susto), sem travar o jogador de forma frustrante.

### 2.2 Recuperação de Calma
* Após **`8s` sem sofrer sustos**, se o humano estiver **Em Grupo (`<= 18 studs` de um aliado ativo)** e em área **iluminada**, sua Barra de Medo reduz gradualmente em **`2 pontos/s`**.
* **Sozinho ou no escuro, o medo não diminui** — mantendo o progresso do Poltergeist e reforçando a necessidade de se reagrupar.

### 2.3 Desmaio, Resgate Cooperativo & Fuga Definitiva
Ao atingir **`100` de Medo**, o humano entra no estado **`Fainted` (Desmaiado / Em Pânico)**:

* **1º Desmaio (Resgatável):**
  * O jogador cai/agacha tremendo no chão e não pode se mover nem usar itens.
  * Inicia um **Timer de Pânico de `35s`** (visível para todos os aliados através das paredes com ícone de socorro).
  * Um aliado pode se aproximar e segurar a interação (`ProximityPrompt`) por **`3.5s`** para acalmá-lo (*"Spray de Coragem / Chacoalhão"*).
  * **Se resgatado:** Levanta com **`40` de Medo** (não zera completamente) e ganha **`3.0s` de imunidade a sustos** para conseguir se reposicionar.
  * **Se o timer de `35s` zerar sem resgate:** O humano perde toda a coragem e é **eliminado**.
* **2º Desmaio (Eliminação Definitiva):**
  * Sem nova chance de resgate: executa uma animação exagerada estilo *Scooby-Doo* saindo correndo em pânico da mansão.
  * O jogador entra no estado **`Eliminated`** e passa para o **modo espectador** acompanhando os colegas até o fim da rodada.

---

## 3. Kit dos Humanos (Removedores de Pragas)

Todos os 3 humanos começam a rodada com o mesmo kit base no MVP (mantendo simplicidade e acessibilidade).

### 3.1 Movimento Base
* **Velocidade de caminhada:** `16 studs/s` (padrão Roblox).
* Sem barra de stamina separada no MVP para manter controles simples em PC, Mobile e Console.

### 3.2 Arma Não Letal (Disparador Ectoplasmático)
Ferramenta inspirada em *Os Caça-Fantasmas* que projeta um feixe luminoso contínuo:

| Parâmetro | Valor MVP | Observação |
| :--- | :---: | :--- |
| **Alcance do feixe** | `28 studs` | Requer linha de visão (não atravessa paredes). |
| **Capacidade / Calor** | `4.0s` de uso contínuo | Ao atingir `100%` de calor, superaquece por **`2.5s`**. Soltar antes esfria a `35%/s`. |
| **Atordoamento no Poltergeist** | `1.2s` acumulados de feixe | Só funciona quando o Poltergeist está **visível**. Feixes de vários humanos somam (2 humanos = `0.6s`). |
| **Quebra de Porta Selada** | `2.0s` de feixe | Desfaz o cadeado ectoplasmático da armadilha **Porta Selada** antes do tempo acabar. |
| **Canalização na Relíquia** | Contínuo (`<= 24 studs`) | Causa dano à integridade da **Relíquia Amaldiçoada** (detalhes na Seção 7). |

### 3.3 Radar Sobrenatural (Medidor PKE)
Indicador compacto no HUD (com feedback visual + sonoro tipo *bip*):

* **Detecção de Proximidade do Poltergeist Invisível:**
  * `> 45 studs`: Sem sinal (silencioso).
  * `26 a 45 studs`: **Sinal Fraco** — bips lentos, agulha tremendo levemente.
  * `13 a 25 studs`: **Sinal Médio** — bips moderados, estática leve na tela do radar.
  * `<= 12 studs`: **Sinal Forte** — bips rápidos, interferência intensa (*"ele está bem aqui!"*).
  * *Regra de design:* O radar indica **proximidade**, nunca a silhueta exata através de paredes — preservando a surpresa.
* **Modo Rastreamento da Relíquia (Ato 2+):**
  * Assim que as 3 Estações de Investigação são concluídas, o radar ganha uma seta/pulso apontando a **direção geral** da sala onde está a Relíquia Amaldiçoada.

---

## 4. O Poltergeist (Entidade)

### 4.1 Estados, Mobilidade & Colisão
O Poltergeist alterna entre três estados principais:

| Estado | Velocidade | Atravessa Paredes Internas? | Visível? | Pode Ativar Armadilhas? |
| :--- | :---: | :---: | :---: | :---: |
| **Etéreo (Invisível)** | `19 studs/s` | Sim | Não (causa interferência no radar) | Sim |
| **Exposto (Visível)** | `15 studs/s` | Não | Sim (com brilho/careta) | Sim (reseta timer de exposição) |
| **Atordoado (Stunned)** | `4 studs/s` (cambaleando) | Não | Sim (animação tonta/cômica) | Não |

* **Atravessar Paredes (Regra de Limite):** O Poltergeist ignora colisão com **paredes internas e portas** enquanto está no estado **Etéreo**, usando `CollisionGroups` no Roblox. **Paredes externas, piso e teto da mansão permanecem sólidos** para impedir que ele saia do mapa.
* **Dinâmica *Scooby-Doo*:** Enquanto invisível (`19 studs/s`), o Poltergeist ultrapassa humanos (`16 studs/s`) para preparar emboscadas. Quando fica **Exposto** (`15 studs/s`), fica ligeiramente mais lento que os humanos — criando a inversão cômica onde os caçadores podem perseguir o fantasma enquanto ele foge esperando voltar a ficar invisível!
* **Pós-Atordoamento:**
  * Duração do atordoamento: **`2.5s`**.
  * Penalidade ao ser atordoado: perde **`15` de Energia Fantasmagórica**.
  * Ao terminar o atordoamento, retorna automaticamente ao estado **Etéreo (Invisível)** e recebe **`1.5s` de imunidade a atordoamento** (evita *stun-lock* infinito dos 3 humanos).
* **Proteção de Transição:** Se o Poltergeist sair do modo Etéreo dentro de uma parede interna, o servidor empurra suavemente sua posição para o ponto válido mais próximo do cômodo (evitando ficar preso na geometria).

### 4.2 Energia Fantasmagórica
Recurso que impede o Poltergeist de disparar todas as armadilhas de uma vez:

* **Energia Máxima:** `100`
* **Energia Inicial:** `60`
* **Regeneração Passiva:**
  * Estado **Etéreo:** `+8 energia/s`
  * Estado **Exposto:** `+4 energia/s`
  * Estado **Atordoado:** `0 energia/s`
* **Bônus de Clímax (*Último Fôlego* — Ato 3):** Quando os humanos desbloqueiam/atacam a Relíquia, a regeneração aumenta em **`+25%`** (`10/s` etéreo, `5/s` exposto).
* **Alcance de Ativação:** Para acionar qualquer armadilha, o Poltergeist precisa estar a no máximo **`35 studs`** dela. Isso garante que, ao se revelar, ele esteja perto o suficiente para correr risco real contra os humanos.

---

## 5. Catálogo MVP de Armadilhas (6 Armadilhas)

As armadilhas são **elementos interativos da Mansão** (posicionadas nos slots dos cômodos durante a geração do mapa). O Poltergeist vê seus ícones destacados através das paredes quando está próximo.

### 5.1 Armadilhas de Susto (Foco em Medo)

| Armadilha | Custo | Recarga (Objeto) | Alcance / Área | Medo Base | Exposição | Efeito Temático (*Poltergeist / Scooby-Doo*) |
| :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| **1. TV Assombrada** | `25` | `18s` | `18 studs` | `25` | `3.5s` | A TV liga sozinha em estática alta e o rosto cartunesco do Poltergeist salta da tela fazendo careta. |
| **2. Surto de Luzes & Grito** | `30` | `20s` | `24 studs` (cômodo) | `22` | `4.0s` | Lustres piscam freneticamente, janelas batem e ecoa um grito teatral — área grande, ideal para pressionar grupos ou salas amplas. |
| **3. Móvel Possuído** *(Quadro / Armadura / Poltrona)* | `35` | `22s` | `14 studs` | `35` | `4.5s` | Um móvel comum ganha vida, sacode e salta com olhos brilhantes — menor alcance, mas maior susto (ótimo perto de minigames). |

### 5.2 Armadilhas de Separação e Atraso (Foco em Isolar)

| Armadilha | Custo | Recarga (Objeto) | Duração | Medo Base | Exposição | Efeito & Counterplay |
| :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| **4. Porta Selada (Bate-Porta)** | `20` | `15s` | `8s` | `5` | `3.0s` | Bate uma porta com estrondo e cria um cadeado ectoplasmático, separando o grupo. Humanos podem esperar `8s` ou quebrar o selo com `2.0s` da Arma Não Letal. |
| **5. Apagão Localizado** | `30` | `25s` | `12s` | `8` | `3.5s` | Desliga a iluminação de um cômodo/corredor. Reduz visibilidade e aplica **`+25%` de medo** a qualquer susto no local (combo direto com armadilhas de susto). |
| **6. Poça de Ectoplasma / Tapete Escorregadio** | `20` | `16s` | `6s` ativa (`2.5s` lentidão) | `5` | `3.0s` | Cria uma área escorregadia no corredor; humanos que pisam derrapam com animação *Scooby-Doo* e ficam **`45%` mais lentos por `2.5s`**, ficando para trás do grupo. |

> **Sinergia esperada:** Um combo clássico do Poltergeist custa `55–65` de energia — por exemplo, **Porta Selada (`20`)** para isolar 1 humano + **Móvel Possuído (`35`)** = `35 × 1.5 = 52.5` de medo em um único susto (ou `65.6` se o cômodo estiver em **Apagão**!), mas deixa o Poltergeist exposto e quase sem energia se os outros colegas quebrarem a porta rápido.

---

## 6. Minigames de Investigação (Ato 1)

Para evitar que os humanos fiquem parados apenas segurando um botão — e incentivá-los a se espalhar —, o Ato 1 exige completar **3 Estações de Investigação** distribuídas em cômodos distintos da mansão.

### Regras Comuns
* **Duração alvo:** `6 a 10 segundos` por estação (rápido e legível em PC, Mobile e Console).
* **Saída instantânea:** O jogador pode cancelar o minigame imediatamente (tecla de sair ou mover-se) caso perceba o Poltergeist no radar.
* **Progresso salvo por etapa:** Se interrompido no meio, a estação guarda as etapas já concluídas (evita frustração excessiva em partidas de 5 min).
* **Erro gera alerta:** Errar um passo emite um som alto e um breve ícone visual para o Poltergeist (revelando onde aquele humano está).

### Catálogo MVP (3 Minigames)
1. **Religar Disjuntor (Skill Check):** Um cursor desliza em uma barra; o jogador clica/toca quando estiver na zona verde **`3 vezes`**. Errar dispara faíscas barulhentas e alerta o Poltergeist.
2. **Sintonia Fantasmagórica (Manter Faixa):** O jogador segura/solta o botão para manter uma onda dentro da faixa alvo por **`3.5s` acumulados** (estilo mini-barra de pesca).
3. **Alinhar Retrato / Engrenagens (3 Cliques):** Três anéis/peças desalinhadas que giram `90°` por clique até formar o símbolo correto (leva ~`5–8s`).

---

## 7. A Relíquia Amaldiçoada (Ato 3 — Clímax)

* **Localização:** Sempre gerada no cômodo de **maior profundidade** em relação ao Hall de Entrada.
* **Estado Inicial:** Protegida por uma porta/barreira selada até que as **3 Estações de Investigação** do Ato 1 sejam concluídas.
* **Destruição:**
  * Integridade total: **`100` pontos** (não regenera no MVP, evitando impasses que estourem os 5 minutos).
  * Humanos destroem a Relíquia mirando a **Arma Não Letal** a até **`24 studs`**.
  * **Taxa de destruição por quantidade de humanos canalizando simultaneamente:**
    * **1 humano:** `5.5 pontos/s` (~`18s` total)
    * **2 humanos:** `10.0 pontos/s` (~`10s` total)
    * **3 humanos:** `14.5 pontos/s` (~`7s` total)
* **Feedback de Clímax:**
  * A Relíquia emite um pulso visual/sonoro para o Poltergeist sempre que está sofrendo dano.
  * A cada `25%` perdido, a Relíquia treme e solta faíscas ectoplasmáticas; ao chegar em `0%`, explode em uma nuvem cômica de fumaça colorida, sugando o Poltergeist em espiral e encerrando a partida com vitória dos Humanos!

---

## 8. Tabela Consolidada de Constantes (`GameConfig.luau`)

Resumo pronto para tradução direta em [GameConfig.luau](../src/shared/GameConfig.luau):

```luau
-- Referência de configuração inicial para o MVP
Match = {
	MaxDurationSeconds = 300,      -- 5 minutos
	RequiredStations = 3,          -- Minigames para liberar a Relíquia
	HumanCount = 3,
	PoltergeistCount = 1,
},

Fear = {
	MaxFear = 100,
	GroupRadius = 18,              -- studs
	NearRadius = 40,               -- studs
	GroupMultiplier = 0.6,
	NearMultiplier = 1.0,
	IsolatedMultiplier = 1.5,
	DarknessMultiplier = 1.25,
	CalmDelaySeconds = 8,
	CalmDecayPerSecond = 2,
	FaintedPanicTimer = 35,        -- segundos até eliminação se não resgatado
	ReviveDuration = 3.5,          -- segundos segurando interação
	ReviveFearLevel = 40,          -- medo após ser reanimado
	ReviveImmunitySeconds = 3.0,
	MaxFaintsBeforeElimination = 2,
},

Human = {
	WalkSpeed = 16,
	WeaponRange = 28,
	WeaponMaxFireSeconds = 4.0,
	WeaponOverheatCooldown = 2.5,
	WeaponStunChargeRequired = 1.2, -- segundos acumulados no Poltergeist visível
	WeaponDoorBreakSeconds = 2.0,
	RadarFarRange = 45,
	RadarMidRange = 25,
	RadarCloseRange = 12,
},

Poltergeist = {
	InvisibleWalkSpeed = 19,
	VisibleWalkSpeed = 15,
	StunnedWalkSpeed = 4,
	MaxEnergy = 100,
	StartingEnergy = 60,
	EnergyRegenInvisible = 8,
	EnergyRegenVisible = 4,
	ClimaxRegenMultiplier = 1.25,
	TrapActivationRange = 35,
	StunDuration = 2.5,
	StunEnergyPenalty = 15,
	PostStunImmunitySeconds = 1.5,
},

Relic = {
	MaxIntegrity = 100,
	DamageRange = 24,
	DamageRateByAttackers = { 5.5, 10.0, 14.5 }, -- 1, 2 ou 3 humanos juntos
},
```
