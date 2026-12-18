# Grimoire · Mais espaço para escrever

**Plano de produto · 18 de dezembro de 2026**

Proposta baseada na [revisão 3b030cb](https://github.com/primo1851/NoteDrawer/tree/3b030cb). As medidas abaixo vêm das regras de layout. A experiência com a mão apoiada e o Apple Pencil ainda precisa de avaliação no iPad.

[Primeira entrega técnica](../../../docs/superpowers/plans/2026-12-18-grimoire-workspace.md) · [Épicos de leitura e escrita](Reading-Writing-Epics.md) · [Guia visual](DESIGN_SYSTEM.md)

## A sessão que queremos melhorar

Estou lendo um livro, encontro uma passagem e abro meu caderno. Escrevo um título caligráfico e três linhas de comentário. Se faltar espaço, amplio o caderno com um toque e mantenho o trecho à vista. Quando termino, volto à mesma frase e à mesma divisão. Amanhã, retomo a mesma página e a mesma caneta pela biblioteca.

A primeira entrega deve melhorar essa sessão inteira até o retorno à frase. A biblioteca entra depois. O critério principal é conseguir terminar a linha sem deslocar a folha para fugir da interface.

## Onde o espaço acaba

![Comparação das larguras em janelas de 768 e 1024 pontos, com o divisor descontado](Redesign-widths.svg)

Em paisagem, o livro e o painel de notas têm mínimos de 320 pt cada. O divisor ocupa 20 pt **dentro** do painel de notas. A partir de 640 pt de largura disponível, a divisão usa as proporções Read (35%), Study (60%) e Write (80%), limitadas pelos mínimos. Abaixo disso o caderno cobre o livro. Em retrato com o caderno embaixo, o limite é vertical e a tabela não se aplica.

| Largura disponível | Study | Write | Caderno expandido | Ganho ao expandir a partir de Write |
|---:|---:|---:|---:|---:|
| 640 pt | 300 | 300 | 640 | 340 |
| 768 pt | 428 | 428 | 768 | 340 |
| 1.024 pt | 594 | 684 | 1.024 | 340 |
| 1.366 pt | 800 | 1.026 | 1.366 | 340 |

Valores arredondados em pontos para a coluna do caderno, antes das margens do papel, zoom, paleta e outros controles. A expansão já existe. A oportunidade é torná-la óbvia quando mudar a proporção não ajuda. Em 768 pt, por exemplo, Study e Write dão exatamente a mesma largura. Hoje, a miniatura usa a proporção pedida. Ela pode sugerir um ganho que a janela não comporta.

## Entrega 1 · Ler, escrever e voltar

**Primeiros mockups a produzir** — o mesmo livro, a mesma página e a mesma escala de escrita nos quatro estados. Comparar uma janela de 1.024 × 768 pt, outra de 768 × 640 pt e o retrato de 768 × 1.024 pt. Incluir um caso abaixo de 640 pt e uma versão espelhada para canhotos.

| Estado | O que fica à vista | Ação principal e saída |
|---|---|---|
| Leitura | Livro e aba discreta na borda escolhida | Tocar ou puxar para dentro abre o caderno. Deslizar verticalmente continua a leitura. |
| Estudo | Duas superfícies, divisor, uma paleta e o comando de expansão | Arrastar ajusta a divisão. Um toque amplia o caderno. O livro conserva a passagem. |
| Escrita ampliada | Folha em toda a largura, paleta móvel e retorno visível | Com trecho fixado, iniciar pela faixa curta se ainda não houver preferência. Permitir soltar o cartão, recolher e voltar à fonte. |
| Escrita em foco | Folha, saída acessível e ferramentas sob demanda | Preservar a preferência de ocultar ferramentas. Sair recupera o estado anterior, inclusive a referência. |

**Primeiro corte.** Mostrar proporções possíveis na janela atual. Se Study e Write coincidirem, oferecer “Expand notes” junto às opções. Manter a escolha de Write para janelas maiores. Conservar “Restore split” ao ampliar. Em janela estreita usar “Hide notes” para voltar ao livro. No retrato empilhado, representar a altura, com a folha embaixo.

**Segundo corte.** Trocar a faixa permanente de 52 pt por controles flutuantes compactos na experiência de estudo. Manter expansão, retorno, ações da página e desfazer ao alcance. Propor uma área de toque de 44 × 44 pt por botão. Se faltar espaço, agrupar ações secundárias no menu atual. Não reduzir o alvo. Posicionar a paleta antes do contato e mantê-la estável durante o traço. Se ela cobrir um cartão ou a linha de escrita, oferecer encaixe na borda oposta. A opção de ocultar durante a escrita deve deixar o canvas imóvel.

**Como medir.** Em uma folha pautada de teste, repetir o percurso com o mesmo zoom e a mesma orientação. Registrar a largura contínua disponível na linha ativa, a altura da folha livre de controles, o número de toques e colisões com a paleta. Descontar margens e sobreposições na linha. Um painel maior sozinho não satisfaz o aceite.

- [ ] Ampliar e restaurar em um toque por ação. Preservar passagem, página, camada, ferramenta, zoom e região de escrita. Tolerância de 2 pt na posição do divisor ao voltar à mesma janela.
- [ ] No segundo corte, recuperar pelo menos 44 pt de altura do canvas no modo ampliado sem referência, comparado à mesma janela no primeiro corte. Conferir também que a linha útil não ficou menor. Se a paleta cobrir a passagem, rever a posição antes de prosseguir.
- [ ] Escrever três linhas sem arrastar a folha para contornar controles. Repetir com a mão esquerda e a direita, em retrato e paisagem e com a referência aberta. Nenhum movimento da folha causado pelo aparecimento da paleta.
- [ ] Em um livro com uma citação e outro com várias, voltar à fonte e reabrir as notas sem perder a seleção correta. Testar também fonte removida, rotação e gesto interrompido.

## Demais entregas

Cada etapa aproveita o que existe no aplicativo. Os números indicam sequência de trabalho. As etapas 2 e 3 podem ser avaliadas separadamente após a primeira.

| Etapa | Mudança proposta | Critério para seguir |
|---|---|---|
| **2 · Ferramentas e caligrafia** | Usar a paleta existente com caneta, borracha, amostra de tinta e favoritos. Dar acesso rápido à espessura e à opacidade pelo controle lateral configurável. No seletor de ponta, reunir ajuste, amostra dinâmica e área de prática. | Trocar entre escrita rápida e Parallel 2,4 mm a 40°, ajustar e voltar sem perder os valores de cada perfil. A prática deixa o caderno e o histórico intactos. A amostra deve refletir a ponta escolhida. |
| **3 · Página e preferências** | Manter uma entrada para página. Separar visualmente “Esta página”, “Novas páginas” e “Visualização”. Hoje o layout de leitura aparece dentro da página atual. Expor atalhos para a mesma configuração de ferramentas nas preferências pessoais. | Identificar o alcance da mudança antes de tocar. Mudar o papel padrão, criar uma folha, reabrir e confirmar que as anteriores mantêm fundo, traços e dimensões. Ajustar a divisão sem gerar uma edição do documento. |
| **4 · Biblioteca** | Aproveitar o cartão Continue. Destacar a última dupla livro–caderno com capa, capítulo e página. Aumentar as capas quando couberem e manter a lista compacta, busca e favoritos. | Um toque retoma a sessão correta após fechar o aplicativo. Com o livro ausente, abrir o caderno e informar como recuperar a fonte. Com a biblioteca vazia, oferecer criar ou importar. |
| **5 · Revisão integrada** | Aplicar o mesmo acabamento aos menus, cartões e painéis restantes. Comparar a experiência completa com a versão de referência no mesmo dispositivo. | Completar a sessão de estudo, desfazer um traço, exportar e reabrir sem regressões. Conferir VoiceOver, texto ampliado, redução de movimento, contraste e transparência. |

### Linguagem visual desde a primeira entrega

- Usar as cores atuais de `ReleaseAppearance` como ponto de partida. Fundo grafite `#141416`, barra `#201F20`, painel `#272628` e dourado `#EBC97E` para seleção e destaque. Manter o modo claro e as preferências existentes.
- Separar aparência da interface, papel do livro, papel do caderno e cor da tinta. Usar o dourado com forma, marca de seleção ou rótulo. Um ícone ativo precisa continuar reconhecível sem cor.
- Usar tipografia do sistema para comandos e preservar a tipografia escolhida no livro. Reduzir bordas repetidas. Usar a mesma superfície flutuante na paleta e na referência, com fundo opaco quando necessário.
- Manter o estilo da caligrafia como referência para as provas de escrita. Reservar ornamentos ao conteúdo criado pelo usuário. Avaliar pressão, suavização e finalização de traços em uma comparação própria, mantendo a geometria da tinta estável durante o redesign.

## Evidência para cada rodada no iPad

| Registrar | Antes | Candidato |
|---|---|---|
| Versão, dispositivo, mão, janela, orientação e zoom | — | — |
| Largura contínua da linha e altura livre em pt | — | — |
| Toques para ampliar e voltar, colisões em três linhas | — | — |
| Passagem, página, ferramenta e zoom após retorno | — | — |
| Fluidez percebida e resultado do Smoothness check | — | — |

Usar um livro e um caderno de teste locais. Comparar capturas sem conteúdo pessoal. Se a sessão perder posição, o Pencil deixar de responder ou a paleta bloquear a linha, corrigir na etapa atual. O envio ao TestFlight continua manual. Esta proposta não altera o formato dos documentos, o motor de tinta nem o fluxo de distribuição.
