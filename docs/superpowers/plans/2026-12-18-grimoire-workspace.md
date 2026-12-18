# Grimoire · Área de estudo · Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal** — Tornar previsível o ganho de espaço antes de escolher a divisão e liberar a linha de escrita sem perder a passagem do livro.

**Architecture** — `DomainWorkspace` continua responsável pela dupla ativa e pela navegação. Uma função pura de geometria alimenta a prévia e o layout. Uma camada local ao caderno posiciona os controles, mantendo as atualizações do Pencil isoladas da árvore do leitor.

**Tech Stack** — iPadOS 17+, Swift 5, SwiftUI, UIKit, Apple Pencil, harness local e XCUITest.

**Spec** — [Grimoire · Mais espaço para escrever, entrega 1](../../../Grimoire.swiftpm/Documentation/Engineering/Redesign.md). Proposta sobre 3b030cb. As outras quatro etapas têm critérios próprios no plano de produto. Detalhar cada implementação depois de avaliar a área de estudo.

## Global Constraints

- Preservar `ReadingSplit`, a memória por dupla e os limites atuais. Expansão é temporária. Manter preferências de lado, modo claro, Calm, posição da paleta e ocultação ao escrever.
- Nenhuma alteração no formato do documento, na geometria do traço, no histórico ou nas coordenadas do papel. Usar o caminho de comandos existente para edições.
- Botões com alvo mínimo de 44 × 44 pt. Preservar ações ajustáveis do divisor, busca de comandos, VoiceOver e saída do modo de foco. Respeitar contraste, transparência e movimento reduzido.
- Trabalhar com a área efetiva de `readingArea(_:in:)` depois das margens de segurança. O tamanho da folha de ajustes pode ser diferente.
- Escopo desta entrega em dois cortes independentes. Validar o primeiro antes de tirar a barra. Sem simulador, monitoramento de builds ou distribuição automática pelo agente. O aceite de gestos depende do iPad.

## Review Focus

| Risco | Resultado esperado | Tarefa |
|---|---|---|
| 639 → 640 pt e janela dividida de 768 pt | Ações compatíveis com o espaço real, sem sugerir ganho inexistente | 1–2 |
| Rotação com os ajustes abertos e notas embaixo | A prévia troca de eixo sem sobrescrever a divisão | 1–2 |
| Retorno após ampliar, inverter lado ou trocar de dupla | Mesma passagem e posição, sem transportar preferências da dupla errada | 2 |
| Texto grande, mão esquerda e referência solta | Comandos alcançáveis, saída visível e linha livre | 3 |
| Levantar o Pencil, interromper um arraste ou voltar do foco | Nenhuma mudança involuntária de zoom, ferramenta ou posição do papel | 3–4 |

## Mapa de trabalho

Caminhos Swift relativos a `Grimoire.swiftpm/Sources/`. Testes e documentação relativos à raiz do repositório.

| Responsabilidade | Arquivo |
|---|---|
| Geometria sem SwiftUI | Criar `Core/Domain/ReadingGeometry.swift` junto a `Core/Domain/BookReading.swift`, que contém `ReadingSplit` |
| Medidas da janela e estado visual temporário | `Features/Notebook/DomainWorkspace.swift`, `Features/Notebook/DomainWorkspace+Reading.swift` |
| Prévia, expansão e fechamento dos ajustes | `Features/Notebook/DomainWorkspace+NotesPage.swift`, `Features/Notebook/DomainWorkspace+PagesLayers.swift` |
| Controles compactos e passagem | `Features/Notebook/DomainWorkspace+Reading.swift`, `Features/Notebook/FloatingPassage.swift`, `DesignSystem/ReleaseAppearance.swift` |
| Composição do canvas, paleta e contato | `Features/Notebook/DomainWorkspace+Layout.swift`, `Features/Notebook/DomainWorkspace+ToolIsland.swift` |
| Provas de regressão | `Grimoire.swiftpm/Verification/main.swift`, `UITests/BookAcceptanceTests.swift`, `UITests/WorkspaceAcceptanceTests.swift` |

## Corte A · Escolher o espaço real

### 1. Uma regra para a janela e a miniatura

- [ ] Em `Verification/main.swift`, junto aos exemplos de `ReadingSplit`, adicionar os casos abaixo para a nova API. Executar o comando **D**. A primeira tentativa deve indicar que `ReadingGeometry` ainda não existe.

```swift
let pair = ReadingSplit(book: UUID(), notebook: UUID(), width: 0.8, height: 0.75, below: false)
func geometry(_ width: Double, _ split: ReadingSplit) -> ReadingGeometry {
    ReadingGeometry(width: width, height: 600, split: split)
}
precondition(geometry(639, pair).axis == .overlay)
precondition(geometry(640, pair).contentExtent == 300)
precondition(geometry(1024, pair).contentExtent == 684)
precondition(geometry(1366, pair).contentExtent == 1026)
var study = pair
study.apply(.study)
precondition(geometry(768, study).contentExtent == 428)
precondition(geometry(768, pair).contentExtent == 428)
precondition(abs(geometry(1024, study).contentExtent - 594.4) < 0.001)
var portrait = pair
portrait.below = true
let stack = ReadingGeometry(width: 580, height: 1024, split: portrait)
precondition(stack.axis == .vertical && stack.contentExtent == 748)
precondition(geometry(580, portrait).axis == .overlay)
```

- [ ] Criar `ReadingGeometry` com `Axis { horizontal, vertical, overlay }`, `axis: Axis`, `panelExtent: Double` e `contentExtent: Double`. Aceitar `init(width: Double, height: Double, split: ReadingSplit)`. Ignorar medidas transitórias inválidas na apresentação. Clampear frações nos intervalos de `ReadingSplit` antes do cálculo.
- [ ] Priorizar vertical se `below && height > width && height > 600`. Usar `min(height - 240, max(260, height * split.height))`. Caso contrário, abaixo de 640 pt usar sobreposição de largura integral. Nas demais larguras usar `min(width - 320, max(320, width * split.width))`. Descontar 20 pt do painel apenas quando dividido. A expansão exibe toda a área e conserva a geometria da divisão para o retorno.
- [ ] Em `DomainWorkspace+Reading.swift`, usar a mesma geometria na escolha do eixo e nas medidas de repouso. Conservar a prévia transitória do arraste e a paginação do livro até o fim do gesto. Rodar **D** e **S**. Registrar o resultado e criar o commit `Share reading geometry between layout and previews`.

### 2. Mostrar o limite e ampliar diretamente

- [ ] Estender `testWritingLayoutGivesNotesMoreSpace` em `UITests/BookAcceptanceTests.swift`. Na janela larga, testar as duas bordas usando a distância até a borda do caderno. Conservar a tolerância de 2 pt do teste atual. Criar o caso para janela limitada e o retorno pelo botão da folha. O controle novo ainda estará ausente antes da implementação.

```swift
let expand = app.buttons["reading.layout.expand"]
XCTAssertTrue(expand.waitForExistence(timeout: 5))
expand.tap()
XCTAssertTrue(app.buttons["Restore split"].waitForExistence(timeout: 5))
XCTAssertFalse(app.buttons["Close book"].exists)
app.buttons["Restore split"].tap()
XCTAssertTrue(grip.waitForExistence(timeout: 5))
XCTAssertEqual(grip.frame.midX, original, accuracy: 2)
```

- [ ] Observar o tamanho de `readingArea` com `onGeometryChange` e guardar somente o último `CGSize` válido enquanto o leitor está montado. Em `splitPreview(_:chosen:)`, copiar a divisão, chamar `apply` na cópia e usar a geometria da tarefa 1. Mostrar a fração efetiva do painel no eixo correto. Preservar os identificadores `reading.layout.Read`, `Study` e `Write` com o mesmo prefixo. Ler o valor efetivo no VoiceOver.
- [ ] Quando Study e Write tiverem a mesma extensão arredondada, explicar “Study and Write use the same space in this window.” e exibir “Expand notes” com identificador `reading.layout.expand` se a divisão estiver aberta. Fechar a folha, expandir sem salvar nova fração e manter o retorno acessível. Com sobreposição, substituir as miniaturas por “Notes already fill this window.” e manter a saída pelo livro. Preservar a opção de empilhar em retrato.
- [ ] Conferir rotação, troca de dupla e reabertura com os dois lados, inclusive em RTL. Rodar **D** e **S**, registrar os casos nativos pendentes e criar o commit `Show effective notebook proportions and offer expansion at the split limit`.

**Aceite A.** Comparar no iPad as dimensões da tabela do plano com o painel real. Uma diferença maior que 2 pt exige conferir margens e eixo antes de redesenhar os controles. Verificar separadamente se a largura contínua da linha melhorou ao ampliar.

## Corte B · Devolver a altura da barra à folha

### 3. Comandos compactos e referência

- [ ] Acrescentar a `UITests/BookAcceptanceTests.swift` uma comparação entre o retângulo do canvas no corte A e no B, com a mesma janela, sem referência e em expansão. Registrar a altura de referência para a janela usada na prova. Validar o limite de 44 pt e a presença da saída. O layout atual de 52 pt reservados deve falhar no ganho de altura.

```swift
XCTAssertGreaterThanOrEqual(canvas.frame.height - baselineHeight, 44)
XCTAssertTrue(app.buttons["Restore split"].isHittable)
XCTAssertTrue(app.buttons["Page settings"].isHittable)
```

- [ ] Em `DomainWorkspace+Reading.swift`, extrair um componente local para os dois eixos. Manter a passagem encaixada fora do canvas. Substituir apenas a linha fixa por uma sobreposição no canto superior, com `WorkspacePanelStyle` e `ViewThatFits`. Reusar ações atuais. Fora do modo de foco, manter expansão ou retorno, desfazer, página e menu. Agrupar título, citações, refazer e troca de caderno quando faltar espaço. Preservar acesso a adicionar página e ocultar notas.
- [ ] Medir os retângulos no mesmo espaço local do caderno. Manter primeiro a posição livre escolhida pelo usuário. Em colisão, tentar o canto livre oposto e depois a apresentação compacta. Nunca mover um painel durante um traço. Manter a posição automática transitória. Se não houver encaixe seguro, conservar a barra anterior e registrar a exceção no teste.
- [ ] Em `FloatingPassage.swift`, preservar a zona de redimensionamento e a rolagem do texto. Testar faixa, cartão, fonte ampliada, espelhamento e escrita com zoom. Só os controles visíveis interceptam toques. Rodar **S** e criar o commit `Float study actions without covering the reference or the writing line`.

### 4. Estabilidade sob o Pencil e saída

- [ ] Ampliar os testes de troca de ferramenta em `UITests/WorkspaceAcceptanceTests.swift`. Capturar o retângulo do canvas antes e depois de mostrar ou esconder a paleta e conferir `XCTAssertEqual(canvas.frame, originalFrame)`. Testar a saída de foco com e sem trecho. No iPad interromper o arraste da paleta e verificar que a última posição confirmada permanece.
- [ ] Em `DomainWorkspace+Layout.swift` e `DomainWorkspace+ToolIsland.swift`, manter uma única paleta e o observador `WritingToolVisibility` no nível da sobreposição. Preservar a opção existente e os 750 ms de retorno. Cancelar retorno pendente se outro traço começar. Evitar observação por amostra no leitor. Controles ocultos não recebem toque nem foco de acessibilidade.
- [ ] Rodar **D** e **S**. Executar o roteiro de três linhas da especificação no iPad quando a versão estiver disponível. Comparar o Smoothness check no mesmo aparelho e registrar percepção separadamente. Conferir que desfazer remove só o último traço.
- [ ] Registrar resultados e pendências em `Grimoire.swiftpm/Documentation/Engineering/Unified-Workspace-Backlog.md` e a decisão implementada em `ADR/008.md`. Criar o commit `Keep writing controls stable through Pencil contact and focus changes`.

**Aceite B.** Registrar a área desobstruída na linha e as colisões, além da altura do canvas. Se o corte B falhar, manter o corte A e a barra anterior na versão candidata. Nenhum dos cortes requer migração de dados.

## Comandos para a implementação

**D · Domínio**, a partir da raiz do repositório. Esperar saída com código zero e todos os casos concluídos.

```sh
(
  set -e
  cd Grimoire.swiftpm
  out=$(mktemp -d)
  swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/*.swift -o "$out/verify"
  "$out/verify"
)
```

**S · Sintaxe e diff**, a partir da raiz, incluindo arquivos novos. Esperar código zero. Registrar a compilação com SDK Apple e o aceite em dispositivo separadamente.

```sh
find Grimoire.swiftpm/Sources Grimoire.swiftpm/Verification UITests -name '*.swift' -exec swiftc -frontend -parse {} +
git diff --check
```
