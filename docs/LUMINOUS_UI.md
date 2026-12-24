# Luminous UI

**Padrão visual para criar e revisar interfaces da Hydra Shell.** A referência é Configurações. Ao editar outro painel, aplique estas decisões à superfície em trabalho; não redesenhe os vizinhos por efeito colateral. O contrato de posicionamento, materiais, entrada e acessibilidade continua em [UI_DESIGN](UI_DESIGN.md). Luminous não é uma opção de tema: deve funcionar sobre Material 3, Tinted Glass e os demais perfis, com qualquer paleta.

## O que deve chamar atenção

1. **Destino.** Na tela de referência, a categoria pequena situa o usuário; o título é o texto mais forte. A seleção permanece identificável mesmo quando o ponteiro passa por outro item. Em um popover simples, basta o título: não transplante a barra lateral inteira.
2. **Objeto.** Se a escolha altera algo visual, mostre o resultado antes dos ajustes. Na Decoração, o objeto é a janela, não as estrelas. Na visão geral de Geral, é a pessoa, não a retícula. Remova mentalmente o efeito: a tela ainda precisa explicar tudo.
3. **Ação.** Agrupe por tarefa. Ícone, título em destaque e filete que se dissipa abrem uma seção; abaixo, rótulos à esquerda, controles alinhados à direita, explicações menores e próximas do rótulo. Uma seção não precisa de outra caixa.
4. **Resposta.** A luz indica onde agir. Acento persistente significa seleção ou valor; brilho breve significa passagem ou foco. Erro, desativação e alteração pendente não podem depender de brilho ou de cor apenas.

## Quatro princípios de interação

Valem para superfícies novas e para as que forem revisadas, não só em Configurações. Julgue-os percorrendo a tarefa com mouse e teclado, em português e na menor largura suportada.

1. **Representação antes da configuração.** Identifique o objeto antes de apresentar suas propriedades. Mostre o aplicativo com nome e ícone, ou a tela com nome, posição e modo atual. Se ainda falta escolher um alvo, ofereça a escolha antes de criar um rascunho. “Todas as janelas” é uma escolha explícita, não um estado de espera.
2. **Demonstração em vez de descrição excessiva.** Faça a amostra responder ao rascunho sem aplicar nada ao sistema. Mudar de flutuante para mosaico deve alterar a composição, não apenas o texto. Mantenha uma descrição curta do resultado para quem não vê a ilustração. Sem movimento, mostre o mesmo estado final. Diferencie ilustração, alteração pendente e resultado confirmado.
3. **Complexidade progressiva.** Ofereça primeiro as escolhas que resolvem a tarefa comum. Revele dependências quando relevantes e reúna precisão, herança, precedência e configuração textual em detalhes acessíveis. Não apague valores ao recolher controles. Se um recurso exigido estiver indisponível, explique por quê e como proceder; nunca esconda erros que impeçam salvar.
4. **Continuidade visual.** Mantenha alvo, resposta à mudança e próximo passo ao alcance ao trocar de etapa ou rolar uma lista. Reserve espaço para ações persistentes; não cubra o último campo. Em telas compactas, reduza a amostra antes de sacrificar a leitura ou o foco. Voltar preserva as escolhas; cancelar não deixa mudanças. Para alterações temporárias de tela, mantenha visíveis o prazo e as ações de confirmação e reversão.

**Critério de revisão:** escolha o primeiro item de uma lista longa, mude uma propriedade, abra detalhes, volte e cancele. O alvo continua identificável? A consequência fica evidente sem ler um manual? O próximo passo está disponível sem atravessar a lista? A resposta deve ser sim mesmo com animações desligadas.

## Construir de fora para dentro

- Preserve o anfitrião e a ancoragem do painel. No modo framed, o painel comum nasce da borda; um popover acompanha seu acionador. Não use a janela de Configurações como molde geométrico para o Launcher, a barra ou o OSD.
- Use `NMaterialSurface` para o plano material e `NBox` quando precisar de um agrupamento independente. Aplique `NDropShadow` à base, não ao texto ou à árvore de controles. Use papéis `HydraColor.mSurfaceContainerLow`, `mSurfaceContainer`, `mSurfaceContainerHigh` para separar planos por tom. Não empilhe cartões com contornos permanentes.
- Em formulários use `NSettingsSection` (`title`, `icon`, `description`, `headerAction`). Ela já desenha o cabeçalho e agrupa o conteúdo para acessibilidade. Evite recriar o filete ou inserir separadores a cada linha. Navegação interna troca conjuntos de conteúdo; filtros locais só mudam o objeto demonstrado.
- Use `NText`, `Style.fontSizeL` e `Style.fontWeightSemiBold` para destaque local, `fontSizeM` para a leitura principal e `fontSizeS`/`fontSizeXS` para ajuda e metadados. Texto principal em `mOnSurface`, apoio em `mOnSurfaceVariant`. Em Configurações, `NSettingsIcon` respeita a escolha entre monocromático e arte colorida. Ações operacionais usam `NIcon`; não espalhe a preferência de ícones de Configurações pelos demais painéis.
- Use `Style.marginXS`/`marginS` entre elementos próximos, `marginM` entre linhas e `marginL` para respiro da superfície. `Layout.fillWidth: true` e `Layout.minimumWidth: 0` permitem encolher. Quebre descrições e use `Flow` para chips. Em largura estreita, empilhe controles antes de cortar rótulos. Multiplique medidas próprias em pixels lógicos por `Style.uiScaleRatio` uma vez; não reescale tokens prontos.

## Iconografia e navegação no Launcher

- Use `NIcon` com nomes semânticos da Hydra. A família principal é Hugeicons Free; conserve Tabler para símbolos sem equivalente e escolhas anteriores. Não espalhe caminhos SVG ou nomes do fornecedor pelas telas. Preserve a arte dos aplicativos, das pastas coloridas e da marca.
- Confira o significado antes da semelhança do nome: fechar não é a marca X; mudo não é volume baixo. Compare a 16, 20 e 24 px, com foco e sem foco. O desenho pode ser pequeno; a área de interação não deve encolher com ele.
- No Launcher, a pesquisa é o ponto de orientação. Priorize os fixados, mantenha o catálogo acessível e deixe o conteúdo da pasta determinar a expansão. Uma coleção vazia deve oferecer o próximo passo, não ocupar a altura de uma grade cheia.
- Ao criar, destaque a pasta resultante. Ao editar, preserve o alvo e mostre uma prévia antes de salvar. Ao abrir vários aplicativos, informe a quantidade antes da confirmação. Não interrompa a organização de aplicativos por indisponibilidade do gerenciador de pacotes.

## Tokens e alcance

Importe `qs.Commons` e `qs.Widgets`. A fonte dos valores é [Commons/Luminous.qml](../Commons/Luminous.qml); os números abaixo explicam as proporções, não são constantes para copiar.

| Token | Papel na interface |
| --- | --- |
| `Luminous.height` / `radius` | Controle regular: 38 / 10, arredondados após escala. Não force essa altura em ações compactas ou esse raio em painéis. |
| `surface` | Base opaca do controle: `mSurfaceContainerHigh` com 4,5% de `mPrimary`. Não substitui o material do painel. |
| `outline` / `hover` | Limite do campo: 45% de `mOnSurfaceVariant` sobre a base; passagem: 11,5% de primária sobre a base. Não contorne seções. |
| `accent` / `echo` | Primária para seleção, valor e foco; terciária para o segundo tom da luz. Não substituem as cores semânticas de erro. |
| `fast` / `travel` | 150 / 240 ms ajustados por `Style.motionTimeScale`: resposta de cor/presença e percurso do brilho. Não são o relógio de abertura do painel. |
| `motion` | Requer movimento habilitado, sem movimento mínimo e sem transição de paleta. Desligado significa estado final legível, não conteúdo invisível. |

**Padrão de projeto não significa ativação global.** [SettingsContent](../Modules/Panels/Settings/SettingsContent.qml) declara `hydraSettingsSurface: true`. `Luminous.inSettings(item)` percorre os pais visuais, não o caminho do arquivo. Um popup reparentado pode perder o contexto; veja [UmbrielColorPicker](../Modules/Panels/Settings/Tabs/Umbriel/UmbrielColorPicker.qml). Fora de Configurações, use `luminous: true` nos controles que expõem essa propriedade pública. Não marque um painel alheio como Configurações nem altere o singleton para forçar a migração. `NIconButton`, por exemplo, detecta o contexto internamente: não atribua `luminous` a ele. Se faltar suporte, estenda o componente compartilhado em mudança explícita e teste os consumidores antigos.

## Escolher o componente

| Necessidade | Componente e contrato |
| --- | --- |
| Ação nomeada | [NButton](../Widgets/NButton.qml): `text`, `icon`, `onClicked`. Cores padrão permitem o brilho de foco/hover. Preserve cores semânticas personalizadas e dimensões compactas. |
| Repetir, fechar ou restaurar | [NIconButton](../Widgets/NIconButton.qml) com `tooltipText`, nome acessível e ativação por teclado. Não use só um glifo clicável. |
| Ligar uma função | [NToggle](../Widgets/NToggle.qml): `checked` vem do dono, `onToggled` devolve o novo booleano. `NCheckbox` para opções independentes de uma lista; `NRadioButton` para escolhas exclusivas visíveis. |
| Escolher numa lista | [NComboBox](../Widgets/NComboBox.qml): `model`, `currentKey`, `onSelected`. Guarde a chave, não o texto traduzido nem o índice. Preserve destaque enquanto o menu estiver aberto. |
| Ajustar quantidade | [NValueSlider](../Widgets/NValueSlider.qml) para linha com valor, `NSlider` para trilho isolado, `NSpinBox` para precisão. No slider horizontal, marcas, preenchimento e cursor mostram progresso. Diferencie `onMoved` de confirmação; não grave a cada quadro da ilustração. |
| Digitar ou capturar | `NTextInput` para texto, `NKeybindRecorder` para atalhos. Preserve foco visível, validação e cancelamento. |

Para uma linha em painel ainda não migrado, o dono fornece o valor e recebe a intenção. Não crie um segundo estado persistente no widget:

```qml
NToggle {
  required property string actionLabel
  required property bool currentValue
  signal changeRequested(bool nextValue)

  luminous: true
  label: actionLabel
  checked: currentValue
  onToggled: checked => changeRequested(checked)
}
```

Passe rótulos por `I18n.tr`. Quando o controle oferecer `defaultValue`, forneça o padrão real, não o valor corrente. Preserve o caminho de restauração e diferencie alteração local de aplicação no sistema. Para linhas interativas próprias, `NStateLayer` pinta; o dono trata entrada. Pressão prevalece sobre hover, desativado não reage, foco de teclado é independente da seleção. Não sobreponha outra camada de hover a um botão pronto.

## Cards com fundo vivo

| Referência no código | Decisão a reutilizar |
| --- | --- |
| [GeneralOverview](../Modules/Panels/Settings/Tabs/General/GeneralOverview.qml) + [ProfileHalftone](../Modules/Panels/Settings/Tabs/General/ProfileHalftone.qml) | Retrato e informações ocupam a zona de leitura. A retícula se revela e a lente acompanha o ponteiro. Para identidade, prefira uma entrada finita a um loop permanente. |
| [NSettingsAppearancePreview](../Widgets/NSettingsAppearancePreview.qml) + [NGlyphBackground](../Widgets/NGlyphBackground.qml) | Glifos atrás de uma amostra material central. O botão de replay atua na amostra, não no formulário. O `Loader` só mantém a ilustração visível. |
| [UmbrielLookPreview](../Modules/Panels/Settings/Tabs/Umbriel/UmbrielLookPreview.qml) + [NGravityStarsBackground](../Widgets/NGravityStarsBackground.qml) | Estrelas dão referência de movimento e transparência atrás da janela. Foco, ausência de foco, borda externa e arraste são comparações locais. A borda e a sombra do rascunho devem continuar fáceis de avaliar. |

**Receita:** título e ação opcional → palco tonal de altura limitada e cantos protegidos → uma textura de fundo → objeto em primeiro plano → legenda ou comparação fora da textura. O efeito ocupa o palco, nunca toda a página. Não use animação contínua em cada linha, em alertas, nem atrás de texto denso. O mapa de espaços de [UmbrielOverviewPreview](../Modules/Panels/Settings/Tabs/Umbriel/UmbrielOverviewPreview.qml) é informação funcional, não a retícula de Geral.

- Adapte a intenção de referências web em Qt Quick. Não embarque navegador, dependências npm ou cores CSS fixas. Registre origem e licença quando reutilizar código. Gravity Stars é uma adaptação comportamental de [Animate UI](https://animate-ui.com/docs/backgrounds/gravity-stars), conceito original de [Brett Jackson](https://www.framer.com/marketplace/components/gravity-particles/).
- Use tinta semântica, proteja contraste no centro e recorte cantos de verdade: `clip: true` sozinho recorta um retângulo. Mantenha a decoração `Accessible.ignored`, sem foco, sem capturar clique, roda ou arraste. `HoverHandler` observa; o conteúdo continua dono da entrada.
- Em efeitos contínuos, só avance com `Luminous.motion`, duração habilitada, janela e item visíveis e interseção com a área rolável. Ao pausar, mantenha uma composição estática. Dimensione em coordenadas lógicas, respeite o DPR do Qt, reutilize recursos e não recrie objetos por quadro. Nunca escreva no compositor a partir do fundo.

## Critério de aceite para cada painel

- [ ] Conferir no LAB da Hydra a hierarquia em claro e escuro, Material 3 e vidro, escala alta, largura estreita e traduções longas. Título, valor, foco e ação principal continuam legíveis?
- [ ] Percorrer com teclado e ponteiro: foco, hover, pressão, seleção, desativado, erro e restauração. A rolagem atravessa a ilustração? Um popup preserva a identidade e devolve o foco?
- [ ] Comparar quadros em movimento normal e reduzido, rolar o palco para fora, ocultar e reabrir. Verificar pausa real e ausência de saltos, vazamentos nos cantos ou erros QML.
- [ ] Confirmar que a demonstração não aplicou configurações, que o painel manteve sua ancoragem e que consumidores fora da mudança não trocaram de estilo. Registrar o que não foi observado como pendente, não como aprovado.

## Shortcuts Studio

O **Shortcuts Studio** substitui o editor legado de atalhos de **Atalhos globais** e **atalhos personalizados** (`UmbrielKeybindsPage`/`UmbrielKeybindsCard`) para criar, revisar e aplicar perfis de atalhos sem tocar no `config.toml` original durante a edição. O estado compartilhado é o singleton `qs.Services.Compositor.ShortcutStudioStore` (abreviação `S`, também exposto como `ShortcutStudioStore` no QML). Ele guarda o rascunho editável (`rows`, `name`, `profileId`, `baseline`), metadados da resposta do CLI (`profiles`, `history`, `active`, `profileName`, `revision`, `sourceChanged`, `pending`, `remaining`, `live`, `mod`, `warnings`, `preview`, `message`), estado de UI (`busy`, `loaded`, `error`, `dirty`, `editable`, `canUndo`, `canRedo`, `changedCount`) e conflitos indexados por `row.id` (`conflicts`, `hasConflicts`).

### Uso

- O frontend não lê o arquivo original diretamente, não ativa perfis automaticamente e não usa os comandos legados `generate`/`commit` para um perfil novo. Toda leitura e escrita passa pelo CLI `Scripts/python/umbriel_shortcut_studio.py`, com uma requisição JSON por `stdin` e uma resposta JSON por `stdout`.
- `S.request(op, args)` cobre `status`, `resume`, `apply`, `confirm`, `rollback`, `original`, `preview`, `history`, `import`, `export` e `delete`. `begin(rows, name, id)` cria apenas uma cópia editável local; `update(row, resolution)` adiciona ou substitui uma linha, aceitando `resolution` vazio, `replace` ou `swap`; `remove(id)`, `setRows(rows)`, `undo()`, `redo()` e `discard()` operam no rascunho local antes de `apply()`.
- Um perfil novo começa em `begin` com `id` vazio e recebe nome editável em `S.name`. O perfil original é preservado em `original`/`baseline`; `S.active` é somente o ID confirmado. Perfis importados, versões do histórico e o original restaurado são exibidos em `preview` por `S.previewReady(items)` e exigem confirmação explícita.
- Conflitos de combinação aparecem em `S.conflicts`; o editor `ShortcutEditor.qml` pede resolução por `accepted(item, resolution)` ou cancelamento por `cancelled()`. `ShortcutProfiles.qml` cobre consentimento, perfis, histórico, importação e fontes (`mode`), sem ativar um perfil por conta própria.
- A interface é uma `ColumnLayout` responsiva com `Layout.fillWidth: true`, hospedada por um `Loader` no card. Componentes reutilizáveis: `NKeycap`, `NKeyChord`, `NVirtualKeyboard` e `NKeyscape`. Textos novos usam `StudioText.t("English", "Português")` e falam em termos do usuário; estilos usam Luminous (`Style.margin*`, `NButton`, `NComboBox`, `NText` etc.) e não introduzem cores ou dimensões fixas.

### Experiência

- Acesso por **Atalhos globais** e **atalhos personalizados**, com edição direta do nome, das teclas e da engrenagem do atalho. Criar um perfil é uma cópia consentida e independente; abrir, importar ou editar não aplica a configuração, e a aplicação continua sendo um teste provisório confirmado explicitamente.
- O modo padrão é **Descobrir**: busca por intenção em português ou inglês (por exemplo, “fechar janela”, “encerrar janela”, “close window”, “abrir terminal”). O resultado pode ser uma ação de **Janelas e sistema** sem pedir identificador de janela, um aplicativo ou uma função da Hydra. As demais escolhas diretas são **Aplicativos**, **Janelas e sistema**, **Funções da Hydra** e **Comando avançado**.
- Combinações mostram o modificador físico (`Super`/`Alt`) e podem ser gravadas, digitadas ou escolhidas no teclado virtual. Ações com parâmetro validam o valor obrigatório antes de salvar.
- O editor é guiado em etapas — o que faz, teclas, opções e confirmar — com navegação sempre visível; apenas os resultados das listas rolam em altura limitada, e as opções avançadas ficam recolhidas por padrão.
- Antes de confirmar, conflitos mostram a consequência: **Substituir** desativa o outro atalho preservando as teclas antigas; **Trocar** só fica disponível entre dois vínculos ativos, com combinações válidas, no mesmo escopo e com apenas um conflito.
- Critério de aceite em português: “fechar” e “encerrar” encontram fechar janela sem pedir identificador; salvar sem ação é recusado; editar a tecla e cancelar não altera o rascunho nem o perfil salvo.

### Segurança

- `apply` é sempre provisório: o CLI valida o conjunto completo de linhas, monta uma árvore candidata privada e ativa a configuração por `umbriel config-replace`, com um watchdog independente de 20 segundos. A aplicação só vira estado confirmado com `confirm` e o `token` pendente; sem confirmação, o watchdog ou `rollback` restaura a configuração anterior.
- `resume` é executado na inicialização para confirmar, retomar ou reverter uma aplicação pendente sem reativar às cegas; `original` exige a revisão atual e restaura a fonte original sem mesclar defaults. `delete` não remove o perfil ativo. `preview`, `history`, `import` e `export` não alteram o estado ativo.
- O backend recusa links simbólicos, caminhos fora da árvore candidata, sobrescrita de arquivo existente na exportação e alterações quando a revisão da fonte mudou. Arquivos de estado e candidatos usam permissões privadas (`0700`/`0600`). O `config.toml` mestre não é alterado diretamente pelo Studio.
- Dados de teste são sintéticos; testes não leem a home real nem a sessão principal. O LAB aninhado é obrigatório e nenhuma publicação, instalação real ou comando de compositor é executado durante a validação estática.

### Teclas e acesso reduzido

- `NKeycap` expõe `legend`, `selected`, `occupied`, `conflict`, `pressedKey` e o sinal `tapped()`. O foco por teclado é visível, a ativação por Espaço/Enter é explícita e o estado desativado não reage. `NKeyChord` exibe a combinação em modo somente leitura, resolve `Mod` para o modificador físico (`Super`/`Alt`) e permanece um texto acessível.
- `NVirtualKeyboard` recebe `chord`, `mod`, `rows` e `submap`, reutiliza o layout de `UmbrielFieldKeyboard.js` e emite `chosen(value)`; a montagem do atalho usa a mesma normalização de `Chords.js` e respeita o `mod` local. O componente é denso em largura estreita, mantém alvos de toque e não captura a sessão real.
- `NKeyscape` recebe `chord`, `mod` e o sinal `keyboardRequested()`. Seu palco usa `NTopographyBackground` como textura de fundo e `NKeycap` em primeiro plano; a decoração fica fora da árvore acessível (`Accessible.ignored`), não recebe foco nem intercepta ponteiro/roda. O palco mantém uma composição legível em movimento reduzido (`Luminous.motion`) e acesso reduzido: o botão pede o mapa de teclas em vez de abrir um teclado sobreposto, e a informação essencial continua disponível como texto acessível.
