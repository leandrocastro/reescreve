# Reescreve

App de barra de menus para macOS. Com o cursor em qualquer campo de texto, aperte **⌥R**, ou
digite **dois espaços** e pare um instante, e o texto do campo é trocado pela versão reescrita
por IA (Claude Haiku 5.5). Não precisa selecionar nada, e ⌘Z desfaz.

> **In English:** a macOS menu bar app that rewrites the text of the focused field with Claude,
> on a shortcut or a double space. The app and this page are in Brazilian Portuguese; the
> rewrite keeps the language you write in.

## O que o app vê e o que envia

O Reescreve pede a permissão de Acessibilidade, que deixa um app ver o que é digitado e
digitar por você. Ele usa a permissão assim:

- **Teclado e mouse:** observa as teclas e os cliques nos outros apps para reconhecer os dois
  espaços e para saber se você seguiu trabalhando enquanto a IA respondia. Cada tecla é
  classificada na hora (espaço ou outra) e esquecida: nada é gravado nem enviado.
- **Texto do campo:** quando você dispara a reescrita, o texto inteiro do campo em foco vai para
  a API da Anthropic (`api.anthropic.com`), junto com o prompt. É o único envio que o app faz:
  não há telemetria nem outro servidor.
- **Área de transferência:** o texto passa por ela na ida e na volta, e o que estava lá antes é
  devolvido no fim.
- **Chave da API:** fica nas Chaves do macOS.

Quem quiser conferir: a observação do teclado está em `Sources/Reescreve/AppDelegate.swift`, e
o que vai para a API em `Sources/ReescreveCore/AnthropicClient.swift`.

## Requisitos

- macOS 13 ou mais novo.
- Swift 5.10 ou mais novo para compilar (vem com o Xcode 15.3). Não há app pronto para baixar.
- Uma chave da API da Anthropic, criada em platform.claude.com, em API Keys. O uso é cobrado
  pela Anthropic de quem criou a chave.

## Instalar

Na pasta do projeto:

```bash
./scripts/build-app.sh --install
```

Compila, põe o app em `/Applications/Reescreve.app` (fechando o que estiver aberto) e abre.
Sem `--install`, o app fica só em `build/Reescreve.app`.

Na primeira vez:

1. **Acessibilidade.** O macOS pede a permissão ao abrir; libere em Ajustes do Sistema →
   Privacidade e Segurança → Acessibilidade. Sem ela o app não consegue copiar nem colar.
2. **Chave da API.** No ícone da barra de menus, "Definir chave da API…".

O app passa a abrir sozinho ao iniciar sessão a partir da primeira vez que roda da pasta
Aplicativos. Para desligar, desmarque "Abrir ao iniciar sessão" no menu.

### Assinatura

O macOS liga a permissão de Acessibilidade e a chave guardada à assinatura do app. O script
assina com o primeiro certificado de desenvolvedor que encontrar nas Chaves, e assim as duas
valem de uma compilação para a outra. Sem certificado, a assinatura muda a cada compilação e é
preciso liberar a Acessibilidade e definir a chave de novo. Para escolher o certificado, passe
`CODESIGN_IDENTITY`.

## Ajustar

- **Prompt:** `~/.config/reescreve/prompt.txt` (menu "Editar prompt…"). Vale já no próximo uso.
- **Dois espaços:** liga e desliga no menu, em "Reescrever ao digitar dois espaços".
- **Atalho, modelo, sons, pausa dos dois espaços e apps em que eles não valem:**
  `Sources/Reescreve/Settings.swift`, e rodar `./scripts/build-app.sh --install`.

## Como funciona

O app seleciona todo o texto do campo (⌘A), copia (⌘C) e desfaz a seleção (→). Envia o texto
para a API e, quando a resposta chega, seleciona tudo de novo, cola por cima (⌘V) e devolve à
área de transferência o que estava nela. Uma seleção feita por você é ignorada: o campo inteiro
é reescrito. Em um documento ou editor de código, "o campo" é o documento inteiro.

Enquanto a IA responde, nada fica selecionado e você pode continuar. Se você digitar, clicar ou
trocar de app nesse intervalo, a reescrita é descartada sem aviso e o texto fica como está: a
resposta já seria de um texto que mudou. Se a IA falhar, o texto também fica como estava.

Duas notas curtas, a segunda mais aguda, avisam que a reescrita começou. Outras duas, que
continuam de onde as primeiras pararam, avisam que o texto novo já está no campo. Uma reescrita
descartada não toca nada e uma que falha toca o alerta do sistema. Os sons do app são gerados
por ele mesmo, para não se confundirem com os de outros. O ícone vira uma ampulheta enquanto
processa e um triângulo quando falha; o motivo aparece no topo do menu.

### Marcações e anexos

Uma pessoa marcada com @ ou um anexo no meio do texto não cabem em texto puro: colado por cima,
o texto reescrito apagaria o que estava ali. Quando o editor copia o campo também como HTML, o
app acha esses objetos nele, manda cada um para a IA como um marcador (`⟦1:Marina⟧`) e cola a
resposta em HTML, com o objeto de volta exatamente como foi copiado. É o editor que o transforma
de novo em marcação, do mesmo jeito que faz quando você copia e cola dentro dele.

Foi conferido nos dois editores do Basecamp, o Trix 2.1 e o Lexxy 1.0. Em outros editores
depende de como cada um marca o objeto no HTML que copia: o app reconhece elementos próprios do
editor (como `<action-text-attachment>`), os que o editor não deixa editar e os que trazem
"mention" na classe ou nos atributos.

Quando não dá para preservar, o app não cola nada e avisa no menu: se a IA devolver o texto sem
algum marcador, ou se o campo tiver uma imagem ou anexo e o app em uso não copiar HTML.

### Dois espaços

Vale como o atalho quando você aperta a barra de espaço duas vezes seguidas (com até meio segundo
entre os toques) e fica meio segundo sem tocar no teclado nem no mouse. Não importa o que veio
antes nem onde o cursor está no texto. Quem emenda a frase seguinte não dispara nada. O ponto
que o macOS põe no lugar dos dois espaços continua funcionando: ele entra no texto antes da
reescrita.

Em terminais, editores de código e no Finder os dois espaços não reescrevem nada, porque ali
"o campo" é um arquivo inteiro, o histórico do terminal ou os arquivos da pasta. O ⌥R continua
valendo em qualquer app.

O app não sabe se o foco está num campo de texto. Dois toques na barra de espaço numa página que
ela rola, ou num vídeo que ela pausa, também disparam: o app seleciona e copia o que ⌘A alcançar
ali e envia para reescrever. Se isso atrapalhar, desligue os dois espaços no menu e fique com
o ⌥R.

## Limites

- **Texto puro:** a resposta é colada sem formatação. Negrito, links e listas formatadas do
  campo se perdem. Marcações e anexos são a exceção, onde o editor permite.
- **Marcações que o app não enxerga:** se o app em uso copia a marcação como texto comum, sem
  nada que a diferencie, ela volta como texto comum.
- **Apps com outros atalhos:** onde ⌘A, ⌘C e ⌘V não selecionam, copiam e colam, o app não
  funciona. Campos de senha estão nesse caso: o macOS não deixa copiar deles.
- **Layout do teclado:** ⌘A, ⌘C e ⌘V são enviados pela tecla que digita cada letra no layout em
  uso, e os testes cobrem ABC, francês (AZERTY), Dvorak e russo. O atalho ⌥R vale pela posição
  da tecla: é a tecla onde o QWERTY tem o R.
- **Idioma:** os menus e as mensagens estão só em português.

## Testes

```bash
swift test
```

Cobrem o que não depende do app rodando (`Sources/ReescreveCore`): a sequência de teclas em um
campo simulado, a escolha das teclas em cada layout, o reconhecimento dos dois espaços, a
geração dos sons, o aviso de texto colado, o pedido à API, a leitura da resposta, o arquivo do
prompt, a cópia da área de transferência e a preservação de marcações, com amostras do que o
Trix e o Lexxy copiam.

## Licença

[MIT](LICENSE).
