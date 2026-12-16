# Página do itch.io: Click for the Boss

Material pronto nesta pasta e o passo a passo para montar a página na estética do jogo.
A pasta `marketing/` tem `.gdignore`: o Godot não importa nada daqui e nada disso entra na build.

## Arquivos

| Arquivo | Onde vai no itch |
|---|---|
| `cover.png` (630x500) | **Cover image** (a capa da loja). `cover@2x.png` é a mesma em 1260x1000, para usar em outros lugares |
| `banner.png` (960x250) | **Theme > Banner** (topo da página). `banner@2x.png` para redes sociais |
| `page_background.png` | **Theme > Background image** (a grade da área de trabalho) |
| `screenshots/01..08` | **Screenshots**, nesta ordem |
| `_builds/micro-clicker/micro-clicker_web_itch.zip` | **Uploads**, marcado como "This file will be played in the browser" |

Para refazer capa e banner: rode `Scenes/marketing/cover_render.tscn` (F6 no editor).
Para refazer as capturas: rode o roteiro `tests/roteiros/capturas_itch.json` e copie
`01_` a `08_` de `%APPDATA%\Godot\app_userdata\micro-clicker\replay_shots\` para `screenshots/`.

## Configuração do projeto (Edit game)

- **Title:** Click for the Boss. **Project URL:** `click-for-the-boss`.

- **Kind of project:** HTML.
- **Classification:** Games. **Genre:** Simulation (ou Other). **Release status:** In development / Released, como preferir.
- **Embed options:**
  - Viewport: **1152 x 648** (a resolução base do jogo).
  - Marque **Mobile friendly** (orientação: *Default*, o jogo se arruma em pé e deitado).
  - Marque **Fullscreen button**.
  - **SharedArrayBuffer support: desmarcado.** A build é sem threads e não precisa dele; marcar só atrapalha.
  - *Click to launch in fullscreen* desmarcado: a tela de "Power" do jogo já serve de clique para liberar o áudio.
- **Languages:** English e Portuguese (Brazil). O jogo abre no idioma do navegador e tem o seletor na tela de "Power" e no Painel de controle.
- **Tags** (até 10): `clicker`, `incremental`, `idle`, `retro`, `windows-98`, `satire`, `surreal`, `dark-humor`, `pixel-art`, `short`.
- **Visibility:** comece em *Draft* ou *Restricted* para conferir a página antes de abrir.

## Tema da página (Edit theme)

A ideia: a página é mais uma janela aberta na mesma área de trabalho do jogo. Fundo escuro com a
grade verde, a coluna central cinza 98 e o texto em verde de fósforo nos títulos.

| Campo | Valor | De onde vem |
|---|---|---|
| Background color | `#232323` | fundo da área de trabalho |
| Background image | `page_background.png`, *repeat: no*, *position: top center* | sprite do fundo |
| Inner column (BG2) | `#0c0c0c` | fundo do terminal `C:\UNIVERSE>` |
| Text | `#c0c0c0` | texto do terminal |
| Links | `#73d0a6` | verde dos contadores e do fósforo |
| Buttons | `#c0c0c0` com texto `#000000` | botão do 98 |
| Embed background | `#000000` | tela de "Power" |

**Fontes:** nos títulos, escolha uma fonte de terminal da lista do itch (**VT323**, se aparecer, é a
que mais combina; senão uma mono como *Roboto Mono*/*Source Code Pro*). No corpo, uma mono
também, tamanho médio. Evite fontes arredondadas ou "fofas", que puxam para o cartoon.

**Layout:** coluna estreita/média, screenshots **ao lado** da descrição (o itch chama de *sidebar*),
para a descrição parecer a saída do terminal e as capturas parecerem janelas ao lado.

> CSS próprio no itch só vale para contas liberadas pelo suporte. Se um dia liberarem, dá para
> fazer a barra de título azul (`#000080` para `#10847e`) nos títulos da descrição.

## Descrição (cole no editor do itch)

O jogo está em inglês, então a página também. Use **Heading** nos títulos e **code/pre** nos
blocos de terminal, para o tema mono pegar.

```
C:\UNIVERSE> run click_for_the_boss.exe
```

**The universe only exists while someone clicks.**

Light, time, gravity, equality: every process of reality is a progress bar, and every bar
needs a pair of hands. Yours. Click to keep the cosmos running, install patches from the store,
keep the processes alive before they halt... and try to keep THE BOSS satisfied.

THE BOSS is watching. Always. He has opinions about your work, your breaks and your existence,
and he shares all of them in the terminal.

```
[17:09:37] THE_BOSS> Click 40 times in 10 seconds. Now.
[17:09:39] THE_BOSS> See? Suffering pays. A little. Temporarily.
```

### Features
- A whole Windows 98-ish desktop, slowly corrupted by the dimension leaking through it.
- THE BOSS: a moody eye with demands, punishments and far too many opinions.
- Processes of the universe that decay if nobody takes care of them (and the universe notices).
- Programs on the desktop: Statistics, Recycle Bin (with files that should have been deleted), Control Panel.
- Prestige layers: reboot the universe for /infinit/bars, format it for /kernel/patches.
- Plays in the browser, on desktop and on mobile. Progress is saved in the browser.
- English and Brazilian Portuguese (Português do Brasil).

### Controls
Mouse or touch. Click. Then click again. That is the job.

```
C:\UNIVERSE> _
```

*(Linha final em português, opcional: "Também em português do Brasil. O Boss reclamou do custo da tradução.")*

## Dicas finais

- **Capa:** o itch corta a capa para 315x250 nas listas; o olho e o cursor ficam no centro e seguem visíveis.
- **Primeira captura** é a que aparece no Google e nos compartilhamentos: deixe `01_area_de_trabalho` primeiro.
- **GIF curto** (5 a 8 s do olho com o efeito de sonho, ou de uma exigência do Boss) é o que mais
  chama atenção nas listas. Grave com o próprio jogo (ShareX ou a Barra de Jogo do Windows) e
  ponha como primeira mídia ou como *Cover GIF* (o itch aceita gif animado na capa).
- **Devlog de lançamento** com a mesma estética: título em formato de comando
  (`C:\UNIVERSE> patch notes`), corpo como saída de terminal e uma fala do Boss no fim.
- **Comunidade:** ative os comentários; o Boss pode "responder" no seu nome, com o mesmo humor.
- Depois de publicar, abra a página no celular e confira o jogo em pé.
