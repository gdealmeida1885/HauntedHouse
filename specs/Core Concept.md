# Haunted House — Core Concept

## 1. Visão Geral & Elevator Pitch

**Haunted House** é um jogo multiplayer competitivo assimétrico **3 contra 1** desenvolvido para **Roblox**, onde três *"Removedores de Pragas"* sobrenaturais invadem uma mansão mal-assombrada para encontrar e destruir a **Relíquia Amaldiçoada** de um **Poltergeist** travesso — tudo isso em partidas rápidas de **até 5 minutos**, com humor cartunesco no melhor estilo *Scooby-Doo* e *Os Caça-Fantasmas*.

* **Plataforma:** Roblox
* **Gênero:** Multiplayer Assimétrico Competitivo (3v1) / Comédia Sobrenatural
* **Duração da Partida:** Máximo de 5 minutos
* **Público-Alvo:** Classificação livre (todas as idades)

---

## 2. Pilares de Design

Estas diretrizes guiam todas as decisões de mecânica, arte e balanceamento do jogo:

1. **Susto com Comédia (Clima *Scooby-Doo*):** O medo no jogo é divertido, exagerado e teatral — nunca violento ou traumático. Perseguições cômicas, inversões repentinas de caçador e caça, caretas e animações cartunescas são o coração da experiência.
2. **União vs. Isolamento:** Os humanos são mais corajosos juntos, mas o relógio e os objetivos os pressionam a se separar; o Poltergeist brilha quando consegue quebrar o grupo e pregar peças em quem ficou para trás.
3. **Partidas Rápidas, Replay Infinito:** Cada rodada cabe em 5 minutos e nunca se repete exatamente igual, graças à reorganização aleatória dos cômodos e objetivos da mansão.
4. **Diversão Justa para Todos:** Fácil de entender nos primeiros segundos, sem barreiras de habilidade excessivas e **estritamente livre de Pay-to-Win (P2W)**.

---

## 3. Narrativa, Tom & Identidade

### História de Fundo
O Poltergeist é um antigo morador que faleceu e ficou preso à sua mansão. Ao longo dos anos, ele espantou todos os que tentaram morar ali — fazendo com que a propriedade ficasse mal cuidada e com aspecto de abandonada.

Muitos anos depois, uma nova família compra a casa e tenta se mudar. Como sempre, a entidade faz seu show de assombrações e comemora achando que expulsou mais uma família com sucesso. O que o Poltergeist não esperava é que, dessa vez, a família contratou uma equipe de **"Removedores de Pragas"** especializados em entidades sobrenaturais.

Agora, o fantasma e os caçadores se enfrentam em uma disputa caótica para decidir quem fica com a casa.

### Tom, Arte & Áudio
* **Estilo Visual:** Cartunesco, expressivo e colorido mesmo nos ambientes escuros (contraste entre a mansão antiga e efeitos neon/ectoplasmáticos das armas e sustos).
* **Humor em Ação:**
  * O Poltergeist faz caretas, provocações e passa correndo pelos corredores.
  * Momentos clássicos de *Scooby-Doo*: humanos perseguindo o fantasma com suas armas e, no segundo seguinte, saindo correndo em pânico quando uma armadilha dispara.
  * Reações exageradas ao susto (pulos, tremedeiras, olhos arregalados) e fuga cômica quando um humano perde toda a coragem.
* **Áudio:** Efeitos sonoros icônicos e cômicos — TV chiando, portas batendo, risadas fantasmagóricas, estática de radar, gritos cartunescos e música dinâmica que acelera na reta final.

---

## 4. Loop da Partida & Condições de Vitória

Cada partida dura **no máximo 5 minutos** e evolui em três atos claros que aumentam a tensão naturalmente:

1. **Ato 1 — Investigação (~1 a 2 min):** Os humanos entram na mansão e exploram os cômodos realizando **minigames rápidos de interação** e objetivos paralelos (pistas, disjuntores, mecanismos) para descobrir a rota e liberar o acesso à parte mais profunda da casa.
2. **Ato 2 — Invasão (~1 a 2 min):** Conforme o time avança para o fundo da mansão, o risco sobe para os dois lados — o Poltergeist usa armadilhas de separação e sustos para isolar e derrubar humanos, enquanto os humanos usam o radar e suas armas para contra-atacar.
3. **Ato 3 — Clímax / Destruição da Relíquia (~1 min):** Os humanos localizam a **Relíquia Amaldiçoada** no ponto mais fundo da mansão e precisam canalizar suas armas/interações para destruí-la, forçando o Poltergeist a defender seu ponto fraco com tudo o que tem.

### Condições de Vitória
* **Vitória dos Humanos (Removedores de Pragas):** Encontrar e destruir a **Relíquia Amaldiçoada** antes que o tempo acabe.
* **Vitória do Poltergeist:** Eliminar todos os 3 humanos (fazendo-os fugir de medo) **ou** impedir a destruição da Relíquia Amaldiçoada até o cronômetro de 5 minutos zerar.

---

## 5. Os Times e Mecânicas Principais

### Time Humano — Os Removedores de Pragas (3 Jogadores)

* **Objetivo:** Cooperar para completar minigames de investigação, avançar até o ponto mais fundo da mansão e destruir a **Relíquia Amaldiçoada**.
* **Pressão de Separação:** O tempo curto (5 min) e objetivos paralelos espalhados por cômodos diferentes incentivam o grupo a se dividir — criando o dilema constante entre **velocidade** (separar) e **segurança** (andar junto).
* **Equipamento (Estilo *Caça-Fantasmas*):**
  * **Armas Não Letais:** Usadas para atordoar, enfraquecer e espantar o Poltergeist temporariamente quando ele se revela, além de auxiliar na destruição da Relíquia Amaldiçoada. Humanos **não podem matar** o Poltergeist diretamente.
  * **Radar Sobrenatural:** Detecta **interferências** quando o Poltergeist invisível está por perto, criando tensão e permitindo que a equipe antecipe emboscadas.
* **Sistema de Medo e Resgate Cooperativo:**
  * No lugar de HP, cada humano possui uma **Barra de Medo**, que enche ao sofrer sustos e armadilhas do Poltergeist.
  * **Isolamento amplifica o medo:** Quanto mais distante dos colegas de equipe, mais medo o humano acumula com cada susto.
  * **Desmaio e Resgate:** Ao atingir 100% de medo, o humano entra em pânico/desmaia e fica incapacitado no chão. Um colega pode ir até ele para **acalmá-lo/reanimá-lo** (ex.: dar um chacoalhão ou usar um spray de coragem).
  * **Eliminação Definitiva:** Há um limite de desmaios (ex.: no **2º desmaio**, ou caso não seja resgatado a tempo), o humano perde totalmente a coragem, sai correndo da mansão e fica fora do restante da rodada. *(Jogadores caídos também servem como isca natural para emboscadas do Poltergeist.)*

---

### Time Entidade — O Poltergeist (1 Jogador)

* **Objetivo:** Proteger a **Relíquia Amaldiçoada** até o tempo acabar ou assustar todos os humanos até que abandonem a casa.
* **Vantagem de Mobilidade:** Para compensar a desvantagem numérica (1 contra 3), o Poltergeist se move **invisível**, consegue **atravessar paredes** e se desloca **ligeiramente mais rápido** enquanto invisível, cruzando a mansão com facilidade para preparar emboscadas.
* **Risco e Recompensa (Invisibilidade vs. Exposição):**
  * Enquanto invisível, o Poltergeist não é visto diretamente, mas causa **interferência no radar** dos humanos próximos.
  * Ao ativar armadilhas, sua **invisibilidade desaparece temporariamente**, deixando-o visível e vulnerável às armas não letais dos humanos (que podem atordoá-lo e espantá-lo).
* **Energia Fantasmagórica (Recurso):**
  * O Poltergeist não pode ativar todas as armadilhas de uma vez. Cada armadilha consome **Energia Fantasmagórica** e/ou possui tempo de recarga, exigindo timing e estratégia em vez de spam.
* **Tipos de Armadilhas:**
  * **Armadilhas de Susto (inspiradas em *Poltergeist*):** Televisão ligando sozinha, luzes piscando, janelas batendo, gritos repentinos, sons assustadores, quadros e objetos possuídos — focadas em aumentar a Barra de Medo (com efeito amplificado em alvos isolados).
  * **Armadilhas de Separação e Atraso:** Trancar portas atrás de um jogador, alçapões ou tapetes escorregadios, apagões localizados e móveis bloqueando corredores — focadas em quebrar a formação do grupo e atrasar os minigames.
* **A Relíquia Amaldiçoada:**
  * É a âncora vital do Poltergeist e a única maneira de derrotá-lo.
  * Spawna aleatoriamente a cada partida, mas **sempre no ponto mais fundo da mansão**. Quanto mais fundo o time humano avança, maior o perigo para o Poltergeist e mais intenso fica o confronto.

---

## 6. Design da Casa & Fator Replay

Para garantir que os jogadores sempre queiram jogar "só mais uma partida":

* **Mapa do MVP — Mansão Vitoriana:** Um único tema visual bem polido no lançamento inicial, repleto de cômodos clássicos (hall de entrada, sala de estar, biblioteca, cozinha, corredores sinistros, porão/sótão).
* **Layout Modular Aleatório:** A cada nova rodada, o **posicionamento dos cômodos** e a **distribuição dos objetivos/minigames** são randomizados. A **Relíquia Amaldiçoada** é sempre posicionada na área mais profunda da configuração gerada naquela partida.
* **Expansão Futura de Mapas:** Após validar o núcleo na Mansão Vitoriana, novos cenários temáticos podem ser adicionados (ex.: Hotel Abandonado, Museu Assombrado, Teatro Antigo).

---

## 7. Inspirações

| Obra | O que trazemos para *Haunted House* |
| :--- | :--- |
| **Scooby-Doo** | O tom leve e cômico, perseguições malucas, inversões entre fugir e perseguir, caretas e humor acessível para todas as idades. |
| **Ghostbusters (*Os Caça-Fantasmas*)** | Fantasia dos "Removedores de Pragas", armas não letais de contenção/atordoamento, radar sobrenatural e estética de tecnologia contra ectoplasma. |
| **Poltergeist** | O repertório clássico de assombrações domésticas (TVs, luzes, janelas, móveis possuídos e sons pela casa). |
| **Left 4 Dead** | Trabalho em equipe sob pressão, punição por se separar do grupo e mecânica de resgatar aliados incapacitados. |
| **Dead by Daylight** | Dinâmica assimétrica de 1 caçador contra grupo, ritmo de objetivos vs. interrupção e tensão de esconderijo/emboscada. |
| **Until Dawn** | Construção de suspense e reações marcantes dos personagens diante de sustos (adaptado para o humor livre). |

---

## 8. Regras Gerais, Monetização & Visão de Futuro

### Diretrizes Inegociáveis
* **Classificação Livre:** Adequado para todos os públicos (sem sangue, violência explícita ou terror pesado).
* **Ritmo Ágil:** Partidas de no máximo 5 minutos, com entrada rápida em nova rodada.
* **Zero Pay-to-Win (P2W):** Jogadores pagantes e não pagantes devem ter exatamente o mesmo nível de justiça e diversão.

### Modelo de Monetização (Opcional / Futuro)
Caso o jogo inclua microtransações, elas devem se limitar a:
1. **Cosméticos:** Skins de roupas, visuais de armas, efeitos visuais de susto, emotes/caretas e trilhas de vitória.
2. **Personagens Novos (Humanos):** Novos Removedores de Pragas desbloqueáveis, mantendo o equilíbrio competitivo.
3. **Entidades Novas:** Novos tipos de assombrações/fantasmas com estilos de jogo próprios, igualmente balanceados.

### Escopo: MVP vs. Pós-MVP
* **MVP (Núcleo Inicial):** 1 mapa modular (**Mansão Vitoriana**), 1 tipo de entidade (**Poltergeist**), kit base dos **Removedores de Pragas** (arma não letal + radar), sistema de medo com resgate, minigames rápidos de interação, armadilhas de susto/separação e destruição da **Relíquia Amaldiçoada**.
* **Futuro (Expansões):** Novos mapas temáticos, novas entidades jogáveis, novos personagens humanos, cosméticos e eventos sazonais (ex.: Halloween).
