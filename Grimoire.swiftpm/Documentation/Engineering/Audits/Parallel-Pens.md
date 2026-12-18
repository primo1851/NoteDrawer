# Auditoria de canetas Parallel

Análise do código em 0511376 e do arquivo fornecido pelo usuário, Halftone_Hospital_Parallel_Pens.brushset. O manifesto identifica o conjunto como HH Parallel Pens. Esta auditoria acrescenta evidência e testes. As configurações das canetas no aplicativo permanecem iguais.

SHA-256 do arquivo original  
`f346c2052f198d7384696205205fbf6ef38887a2db6c9d139c50e43c221ce4b0`

## O que foi verificado

O ZIP tem 15 entradas. A leitura de cada entrada pelo Python zipfile verificou seus CRCs. Os três arquivos Brush.archive foram decodificados como plists com referências de objetos. Examinei as formas e as miniaturas incluídas pelo autor.

Executei o código atual de leitura de Library e archiveIndices, os tipos BrushSettings e AdvancedDynamics e a função importSettings sobre os arquivos descomprimidos. A adaptação de teste substituiu somente o acesso ao ZIP por uma pasta local. As funções de pressão, limites, textura e relatório de compatibilidade vieram do código atual.

Esse teste confirma a leitura dos parâmetros e sua conversão. Não executa a descompressão Apple Compression, a decodificação de imagens no UIKit ou a renderização Metal. As miniaturas mostram a amostra fornecida pelo autor. Elas não foram produzidas pelo Grimoire durante esta análise.

O arquivo original, suas imagens e suas definições completas não foram adicionados ao repositório. Os testes permanentes usam metadados numéricos e as fórmulas do aplicativo.

## Canetas próprias e fidelidade da prévia

Executei a função PenFeel.radius atual para as oito pontas nativas. A tabela mostra o diâmetro relativo ao tamanho escolhido, em pressão leve de 15%, média de 50% e máxima. A velocidade é 200 pt/s, o Pencil está vertical, gamma é 1 e Natural strokes está desligado. A medição se refere ao cálculo de largura antes da estabilização e do acabamento do traço.

| Ponta | Pressão leve | Média | Máxima | Característica do modelo |
|---|---:|---:|---:|---|
| Fineliner | 89,8% | 94% | 100% | Largura quase constante |
| Fountain | 67,8% | 84,5% | 104,5% | Pressão e movimento lento aumentam a largura |
| Dip | 10% | 35,1% | 94,9% | Alto contraste entre filete e traço cheio |
| Parallel | 100% | 100% | 100% | Contraste vem da geometria da ponta |
| Pencil | 66% | 80% | 100% | Inclinação pode aumentar a faixa de sombreado |
| Ballpoint | 81,3% | 89% | 100% | Variação discreta com pressão |
| Sketch | 32,7% | 57,6% | 100% | Variação maior e finalizações próprias |
| Inker | 45,5% | 67,8% | 97,1% | Variação de pressão com influência da velocidade |

**Divergência confirmada na prévia rápida.** VectorInkView.width usa PenFeel.radius quando existe uma ponta própria. WritingStrokePreview usa VectorBrushProfile.radius. Para esses perfis a prévia genérica varia aproximadamente de 15% a 50% e 100% nas mesmas pressões, exceto Parallel, que permanece constante.

Assim, uma Ballpoint ou Fineliner pode parecer muito mais sensível à pressão na amostra. A prévia também não representa todo o acabamento, como depósito, secagem, suavização e finalização. A área de prática é uma evidência mais próxima da escrita porque usa um VectorInkView separado.

A correção indicada é compartilhar o cálculo da ponta entre amostra e escrita, com velocidade e inclinação de referência declaradas. Essa auditoria registra a divergência. Não modifica a resposta das canetas.

## Resultado das importadas

| Caneta | Pressão altera o tamanho no Grimoire, com gamma 1 | Textura | Relatório de compatibilidade atual |
|---|---|---|---|
| Parallel Clean Tilt | De 95% a 100% do diâmetro configurado | Sem Grain.png | Modo de renderização |
| Parallel Real Tilt | Diâmetro constante | Profundidade de 60,67% | Brilho e contraste do grão, mistura do grão e renderização |
| Parallel Streaky Tilt | De 94,5% a 100% | Profundidade de 13% | Brilho e contraste do grão, mistura do grão e renderização |

Esses intervalos são a saída calculada do sensor do Grimoire. O arquivo define a intensidade de pressão. A resposta real do Procreate precisa de comparação no dispositivo.

As três têm opacidade de 100%, sem resposta de opacidade à pressão, sem afilamento Apple Pencil nas pontas e com espaçamento e suavização de posição declarados como zero. A adaptação nativa ainda aplica o condicionamento de sensores do Grimoire.

Real e Streaky usam exatamente os mesmos bytes de Shape.png e Grain.png. A distinção está nos parâmetros, incluindo pressão, profundidade e contraste. Não seria correto gerar duas pontas geométricas diferentes apenas pelos nomes.

## Orientação da ponta

Todas as importadas têm shapeAzimuth ligado. Elas acompanham o azimute, a direção da projeção do Pencil sobre a tela. Seus parâmetros de tamanho e opacidade por altitude estão zerados. Os campos de arredondamento por pressão e inclinação têm valor e mínimo iguais a 1, portanto não demonstram uma variação ativa da forma neste arquivo.

A Clean usa uma imagem fina vertical, com região clara de aproximadamente 16 × 266 px, e um deslocamento angular de −90°. Real e Streaky usam a mesma imagem fina horizontal, com região clara de aproximadamente 174 × 8 px. Os valores vêm de uma máscara de luminosidade acima de 50%. A geometria vertical da Clean e seu deslocamento se compensam. A orientação efetiva de referência é equivalente nas três.

O Grimoire também ativa barrel roll por padrão em pincéis com shapeAzimuth quando a escolha ainda não foi salva. A função importSettings retorna roll desligado, mas BrushSettings.followsRoll o reativa por essa regra. Brush Studio carrega esse valor efetivo. Em Apple Pencil Pro a orientação pode somar azimute e rotação do corpo.

Essa rotação adicional vem de uma decisão de compatibilidade do Grimoire. O arquivo enviado não a demonstra como uma escolha explícita do autor. Para uma comparação controlada, avaliar primeiro com “Barrel roll turns the shape” desligado e depois ligado. A diferença não aparece num Pencil que não fornece roll.

## Comparação com a Parallel própria

| Comportamento | Parallel própria | HH Parallel importadas |
|---|---|---|
| Motor normal de escrita | Contorno vetorial de uma ponta retangular | Carimbos da forma importada pelo motor de pincéis |
| Orientação inicial | Ângulo fixo, com 40° como referência | Segue azimute |
| Rotação do corpo | Opção explícita Fixed, Relative ou Follow | Pode ficar ativa pela regra automática de compatibilidade |
| Pressão | Não altera o diâmetro | Alteração pequena em Clean e Streaky, nenhuma em Real |
| Filetes | Relação geométrica padrão de 8% da largura | Relação aproximada da máscara de 6% na Clean e 4,6% nas outras |
| Aparência seca | Faixas geométricas com Dry, streaky ink | Imagem de textura e parâmetros importados |
| Suavização | Ajuste Steadiness do Pencil response | Suavização própria do pincel importado, zero neste conjunto |
| Ajustes rápidos | Painel de caneta vetorial | Controles e Brush Studio do pincel importado |

Os tamanhos iniciais convertidos ficam em aproximadamente 15,19 pt para Clean, 15,71 pt para Real e 15,67 pt para Streaky. O importador usa uma referência provisória de 120 pt com os limites do arquivo. Esses números não estabelecem equivalência física com o tamanho exibido no Procreate. É preciso igualar a largura visível sobre a mesma folha e no mesmo zoom.

### Continuous hairlines exige atenção

Na própria Parallel de 2,4 mm, o filete geométrico padrão de 8% corresponde a 0,192 mm. Continuous hairlines aplica um mínimo geométrico de 0,5 mm. Isso pode engrossar conexões pequenas de maneira perceptível. A espessura efetiva na direção de um movimento também depende do ângulo da ponta.

Essa opção não é aplicada automaticamente às pontas importadas neste caminho. Ela deve ser comparada separadamente ao avaliar letras estreitas e espaços internos. Os testes verificam a geometria com a opção ligada e desligada.

## Onde a importação aproxima o resultado

- Real e Streaky pedem grainBlendMode 27. O motor usa multiplicação do grão e já informa essa diferença.
- Os ajustes de brilho e contraste de suas texturas não são reproduzidos. Os valores de contraste são aproximadamente 0,22 em Real e 0,072 em Streaky, com brilho de −0,0118 em ambas.
- As três ativam renderingMaxTransfer e renderingModulatedTransfer. O relatório avisa que a renderização é aproximada.
- As três configuram oito formas no mesmo ponto, sem dispersão ou aleatoriedade. O Grimoire aproxima esse acúmulo aumentando o fluxo de 0,9 para praticamente 1. Isso preserva cobertura, mas não prova equivalência com o modo de composição original.
- A regra adicional de barrel roll não aparece no relatório de compatibilidade atual. A comparação deve registrar essa escolha explicitamente.

## Avaliação

A Clean é a referência inicial mais útil para comparar geometria, espessura e orientação, pois não tem grão. Real e Streaky são os casos mais úteis para avaliar a aproximação de textura e cobertura.

A Parallel própria atende melhor a um ângulo fixo para caligrafia. As três importadas pedem uma ponta que acompanha a orientação do Pencil. Para uma comparação justa, primeiro igualar largura, opacidade, folha e zoom. Depois variar somente um sensor ou acabamento por vez.

Prioridades de melhoria indicadas pela auditoria

1. Corrigir a prévia das pontas próprias para usar o cálculo específico de PenFeel, mantendo a Parallel de largura constante.
2. Expor separadamente o seguimento de azimute e a rotação do corpo na importação, incluindo essa decisão no relatório.
3. Dar controle explícito à espessura mínima dos filetes de Continuous hairlines, com a prévia indicando o resultado.
4. Comparar o modo de mistura e o contraste das texturas Real e Streaky antes de prometer fidelidade visual.
5. Apresentar os ajustes rápidos de tamanho e opacidade também para pincéis importados, usando o caminho de edição próprio deles.

## Evidência de execução

- As três definições passaram pela leitura de plist e conversão isolada com o código atual do aplicativo. As configurações convertidas satisfizeram AdvancedDynamics.valid.
- As oito pontas próprias tiveram a função de largura executada nas pressões da tabela.
- A suíte de domínio passou com 227 casos. O novo caso confere os metadados numéricos desse conjunto, avisos de mistura e renderização, resposta de pressão, filetes da Parallel própria e orientação das pontas.
- As verificações de sintaxe Swift passaram para os caminhos de dispositivo e simulador. Esses resultados não estabelecem compilação com o SDK Apple nem fidelidade de renderização.

## Prova no iPad

Usar primeiro a própria Parallel a 40°, depois cada uma das três importadas na mesma linha da folha de teste.

- Fazer linhas horizontais, verticais e diagonais sem variar a mão. Depois mudar apenas o azimute.
- Fazer pressão leve, média e firme. Esperar pouca variação em Clean e Streaky e tamanho estável em Real e na própria Parallel.
- Em Pencil Pro, repetir com barrel roll desligado e ligado, registrando azimute e rotação separadamente.
- Escrever “minimum” e uma frase curta. Comparar a própria Parallel com Continuous hairlines desligado e ligado.
- Comparar Real e Streaky em áreas preenchidas e em curvas lentas, conferindo textura, cobertura e acúmulo.
- Reabrir a página, desfazer um traço e exportar para conferir consistência com a tinta salva.

O resultado físico, o atraso percebido e a equivalência com o Procreate permanecem pendentes. Não foi executado simulador nem acompanhado build.
