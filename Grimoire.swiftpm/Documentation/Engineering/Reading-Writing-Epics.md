# Grimoire · Épicos de leitura e escrita

Proposta para o projeto KAN com base na revisão c536866 e nos cartões visíveis do quadro. Os códigos P0 a P2 indicam a ordem sugerida. As referências KAN indicam trabalho relacionado e preservam a hierarquia atual.

[CSV para o Jira](Reading-Writing-Epics.csv) · [Plano de escrita](Writing-Feel-Plan.md) · [Decisões de layout](ADR/005.md)

## P0 · Abrir documentos e recuperar o estudo com segurança

Quero importar um PDF e abrir uma citação exportada com a confiança de que minhas anotações estão protegidas.

- Validar a geometria de páginas e imagens antes de alocar memória. Informar a página problemática e oferecer uma ação de recuperação.
- Testar a abertura de links grimoire:// com o aplicativo fechado e aberto. Se a fonte estiver ausente, preservar a sessão e indicar como localizar o livro.
- Conferir o registro do esquema de URL e a presença do manifesto de privacidade no pacote distribuído.

**Aceite** — Importar um PDF válido, um truncado e outro com dimensões inválidas. Cancelar ou repetir uma falha deve preservar o caderno anterior e evitar cópias parciais. Um link válido deve abrir a passagem correta nos dois estados do app.

Relacionados a [KAN-2](https://primodevtest.atlassian.net/browse/KAN-2), [KAN-3](https://primodevtest.atlassian.net/browse/KAN-3) e [KAN-6](https://primodevtest.atlassian.net/browse/KAN-6). Conferir a correção em revisão de KAN-3 antes de abrir subtarefas.

## P1 · Escrever com a largura inteira e consultar o livro

Quero terminar um parágrafo à mão enquanto consulto a passagem que estou estudando.

- Acrescentar Referência compacta aos modos existentes. Fixar o trecho selecionado em uma faixa superior ajustável, com capítulo e retorno à fonte.
- Permitir inverter os painéis e posicionar as ferramentas para destros e canhotos. Manter o divisor livre no modo de estudo.
- Integrar o avanço automático existente à faixa de referência. Restaurar a divisão anterior com um toque.

**Aceite** — Em uma janela de 1.024 pontos, comparar os 704 pontos atuais do painel de notas com a largura disponível no modo compacto. O caderno deve ocupar toda a largura útil entre as margens de segurança. Escrever três linhas sem arrastar a folha horizontalmente. Alternar entre retrato e paisagem, voltar à divisão e conferir passagem, zoom e linha de escrita. A barra deve deixar o fim da linha livre.

Relacionado a [KAN-5](https://primodevtest.atlassian.net/browse/KAN-5). Validar também com texto ampliado e movimento reduzido.

## P1 · Ajustar o Apple Pencil à escrita e à caligrafia

Quero alternar entre uma anotação rápida, um título caligráfico e um desenho sem recalibrar a caneta a cada troca.

- Salvar perfis independentes de escrita, caligrafia e desenho. Reaproveitar a área de prática e permitir restaurar o perfil anterior.
- Ajustar suavização, pressão e resposta à velocidade. Comparar a Parallel de 2,4 mm a 40° com 1,5 mm. Testar rotação quando disponível.
- Comparar o traço durante a escrita, ao levantar a ponta, depois de reabrir e no PDF. Manter os traços antigos com a geometria original.

**Aceite** — No mesmo iPad e papel, escrever “minimum”, “illuminate” e uma frase rápida em três níveis de zoom. Verificar espaços internos abertos, linhas finas contínuas e cantos definidos. Repetir três séries de 30 traços e registrar quadros perdidos e tempo de processamento ao levantar a ponta. Avaliar separadamente o atraso percebido. Trocar de perfil deve restaurar os ajustes anteriores.

Relacionado a [KAN-4](https://primodevtest.atlassian.net/browse/KAN-4). Conferir nome, valor e unidade dos controles com VoiceOver.

## P2 · Ler com conforto e retomar a sessão

Quero voltar à mesma frase e à linha onde parei de escrever, mesmo depois de mudar a apresentação do livro.

- Reunir tipografia, margens e espaçamento nos ajustes do leitor. Avaliar Paper, Sepia, Graphite e Midnight com o caderno aberto.
- Restaurar a passagem por posição no conteúdo, junto com página, zoom e posição visível da folha por par livro–caderno.
- Testar texto ampliado, VoiceOver e movimento reduzido. Isolar os controles de tipografia e marcações em componentes próprios.

**Aceite** — Marcar uma frase, ampliar a fonte, girar o iPad e reabrir pelo menu Continuar. A frase e a linha de escrita devem ficar visíveis. Alterar um segundo livro e verificar que as preferências do primeiro foram preservadas. Conferir contraste e alcance dos controles nos quatro temas.

Relacionados a [KAN-4](https://primodevtest.atlassian.net/browse/KAN-4) e [KAN-5](https://primodevtest.atlassian.net/browse/KAN-5). Compartilha a restauração de posição com Referência compacta.

## P2 · Navegar entre passagens e anotações

Quero encontrar minhas reflexões a partir do livro e retornar à fonte a partir do caderno.

- Oferecer Destacar, Anotar, Citar e Vincular na seleção. Reutilizar as citações e âncoras existentes, com livro, capítulo e página quando disponível.
- Exibir as notas ligadas ao trecho e permitir selecionar uma delas. Preservar a posição de retorno quando houver várias notas.
- Guiar a primeira citação com uma dica dispensável e retomável. Oferecer religação manual para uma referência ambígua.

**Aceite** — Vincular duas notas à mesma passagem, alternar entre elas e retornar ao trecho depois de mudar a fonte. Abrir o link exportado com o app fechado. Para uma fonte ausente ou ambígua, manter a nota acessível e pedir a escolha do destino. Retomar o tutorial a partir da última etapa concluída.

Depende da abertura segura de links do P0. Relacionados a [KAN-2](https://primodevtest.atlassian.net/browse/KAN-2), [KAN-6](https://primodevtest.atlassian.net/browse/KAN-6) e [KAN-7](https://primodevtest.atlassian.net/browse/KAN-7).

## Importação no Jira

**Já importado em 17/12/2026:** [KAN-86](https://primodevtest.atlassian.net/browse/KAN-86) (P0), [KAN-87](https://primodevtest.atlassian.net/browse/KAN-87) e [KAN-88](https://primodevtest.atlassian.net/browse/KAN-88) (P1), [KAN-89](https://primodevtest.atlassian.net/browse/KAN-89) e [KAN-90](https://primodevtest.atlassian.net/browse/KAN-90) (P2). Não importe o CSV de novo, para evitar duplicados. As instruções abaixo ficam só como registro.

Conferir possíveis sobreposições na lista completa do KAN. Importar o CSV em UTF-8 com separador vírgula. Mapear Summary, Issue Type, Description e Labels. Se o projeto solicitar Epic Name, usar a coluna correspondente. Verificar na prévia cinco itens do tipo Epic. Cada descrição contém o escopo e o aceite. Os vínculos são referências textuais.
