# hydra-shell

Fork pessoal e fortemente customizado do [Noctalia Shell](https://github.com/noctalia-dev/noctalia-shell), com sessão nativa **Umbriel**. A Hydra mantém protocolos Wayland genéricos para captura/idle, mas estado e ações de compositor vêm exclusivamente da Umbriel.

---

## Instalação

Arch Linux / CachyOS, com Umbriel já instalado, a partir de um checkout com
as alterações commitadas desta linha de desenvolvimento:

```bash
bash Scripts/bash/install.sh
```

O instalador usa a branch do checkout local quando executado dessa forma
(alterações não commitadas não são copiadas), instala as dependências sem
instalar outro compositor, provisiona as binds e mantém as opções existentes do
compositor. A Hydra é iniciada imediatamente numa sessão Umbriel ativa ou pelo
autostart idempotente no próximo login. Sem Umbriel, o instalador recusa a operação;
o runtime registra sessão não suportada e não seleciona backends alternativos.

Compatibilidade de ações: a Hydra usa a interface atual da Umbriel oficial
(`0.1.0.r1459.2952bbc-1`): `umbriel msg <ação> [argumentos...]`, com argumentos
separados, e ações de configuração como `workspace-switch 1`,
`scratchpad-toggle hydra-default` e `spawn kitty`. A sintaxe antiga
`ação:argumento` não é suportada; consulte `umbriel msg --help` da instalação.
Workspaces em outro monitor usam `workspace-switch 1 --output DP-2`, não
`1/DP-2`; nomes numéricos usam `workspace-switch --name 3 --output DP-2`.

Com Qt 6.12, os tokens da Hydra vêm de `qs.Commons.HydraColor`
(`Commons/HydraColor.qml`). O nome evita colisão com o singleton `QtQuick.Color`
introduzido nessa versão; componentes e extensões devem usar `HydraColor.*`.

## Proteção dos dados e da sessão

- **Instalação (H05).** Para atualizar outro checkout, a Hydra só avança a
  branch instalada se ela for ancestral da revisão buscada. Se houver alterações
  locais ou commits exclusivos, reconcilie-os antes de repetir. Um diretório
  limpo não garante que todos os commits estejam na origem.
- **Bloqueio (H01).** O lançador, o menu, os atalhos IPC e a inatividade pedem
  o bloqueio pelo mesmo serviço. O comando personalizado de inatividade tem
  prioridade sobre o da sessão; sem comandos, a Hydra usa `loginctl lock-session`.
  Pedir o bloqueio não comprova que ele ocorreu: os hooks e as pausas de coleta
  dependem do `LockedHint` da sessão no logind. É necessário um bloqueador que
  atenda ao pedido e informe o estado. O tema SDDM não substitui esse bloqueador.
- **Atalhos (H08).** Se o provisionamento ou a sincronização da Edge Shelf
  encontrar uma edição mais recente, a operação é recusada em vez de regravar
  dados antigos. Recarregue os atalhos e repita a operação.
- **Tempo de tela (H07).** Antes de recuperar um histórico inválido, a Hydra
  preserva o arquivo ao lado do original, com sufixo `.invalid`. Se a cópia já
  existir, a preservação falhar ou a leitura for negada, a sessão continua
  contando apenas em memória. Guarde os arquivos, corrija o acesso ou mova a
  cópia anterior para outro local e reinicie a Hydra. Não apague a única cópia.

### Fontes e atualizações de plugins

Use apenas repositórios HTTPS de confiança, sem credenciais, parâmetros ou
fragmentos na URL. A consulta usa argumentos separados, não comandos de shell
montados com dados do catálogo. O identificador começa com letra ou número ASCII
e aceita também ponto, hífen e sublinhado. O manifesto precisa corresponder ao
plugin e à versão solicitados, com entradas locais existentes e sem links
simbólicos. Isso reduz o risco de trocar arquivos fora do plugin, mas **não
isola o código QML** de uma fonte em que você decidiu confiar (H04).

A atualização prepara o diretório novo separadamente, preserva `settings.json`
e substitui a árvore inteira para não deixar arquivos obsoletos. Exige GNU
`mv --exchange --no-copy` e suporte do sistema de arquivos à troca atômica.
Sem esse suporte, a atualização falha em vez de copiar por cima. Para plugins
ativos, a versão anterior fica disponível até a confirmação de carga; em caso
de recusa, a Hydra desfaz a troca e tenta recarregar a versão anterior. Plugins
desativados permanecem desativados e não são executados para testar a atualização
(H02/H03). O lote continua após uma falha e informa quais itens falharam, sem
anunciar sucesso geral (H16).

## Variantes visuais globais

Em **Configurações → Interface do usuário → Aparência → Aparência do shell**,
escolha **Material 3**, **Tinted Glass**, **Liquid Glass**, **Frost**, **Aurora**,
**Obsidian**, **Lume**, **Afterglow**, **Y2K** ou **Washi**. Material 3 continua
sendo o padrão, inclusive para configurações existentes. A escolha é persistida em
`ui.visualVariant` e não altera a paleta, a receita de cores, templates, ícones,
layouts ou navegação.

Tinted Glass usa o wallpaper estático do monitor, desfocado uma vez por janela,
sob uma camada da paleta Hydra. Os preenchimentos internos mantêm a profundidade;
a tonalidade/cobertura, o desfoque e a iluminação discreta das bordas são
ajustáveis. Um acabamento GPU comprime apenas os tons do wallpaper que
prejudicariam o contraste dos textos, sem substituir o motor de temas.

Os oito perfis compartilham esse pipeline: Liquid Glass acrescenta lentes e
refração nas bordas; Frost prioriza difusão e cobertura; Aurora acrescenta luz
colorida pela paleta; Obsidian usa superfícies sólidas e geometria definida;
Lume combina cobertura leve e contraste adaptativo; Afterglow traz chrome
quente, bloom e grão/scanlines; Y2K combina chrome mais marcado e vidro;
Washi aplica pigmentos suaves e fibras de papel fosco. Washi é uma linguagem
de material, não outro motor de renderização. Cores do wallpaper continuam
vindo do sistema dinâmico da Hydra, sem uma segunda extração de paleta.

Além de cobertura, blur e bordas, os perfis relevantes expõem **Iluminação**,
**Textura** e **Refração** (`ui.materialLighting`, `ui.materialTexture`,
`ui.materialRefraction`, de 0 a 1). A prévia usa os componentes reais sem
executar ações do sistema. Acabamentos são estáticos e compartilhados;
cards cromados usam gradientes nativos em vez de blur ou shader por controle.

O material acompanha barra/frame, Dock, Dashboard, Launcher, Configurações,
notificações, OSD, menus e popups compartilhados. O vidro mostra o wallpaper,
**não as janelas atrás da shell**, e não depende do blur do compositor.
Desativar **Desfoque de fundo**, ativar desempenho ou usar renderização por
software mantém fundos sólidos legíveis. Wallpaper desativado, ausente,
inválido, de cor sólida ou em vídeo também usa o fundo sólido; o vidro não
reproduz vídeos nem a animação de troca do wallpaper.

## Temas oficiais e primeiro uso

Novas configurações iniciam em **Hydra Glacier · Escuro · Material 2025**,
com cores predefinidas e barra Framed. Os presets oficiais, nesta ordem, são
**Glacier, Sage, Cobalt, Ember e Graphite**, todos com variantes Escuro/Claro,
containers Material e paleta terminal completos. Seus anchors autorados são
preservados também pelos templates; temas predefinidos não passam pelo Tinted.
O nome antigo `Hydra (default)` / `Hydra-default` resolve para Glacier.
Outros temas e escolhas explícitas de Material 2021 continuam preservados.

O primeiro uso tem cinco etapas: **Telas → Seu estilo → Conheça a Hydra →
Seus controles → Pronto**. A rail indica progresso; não há configuração
detalhada de barra, Dock ou engine de cores nesse fluxo.

- **Telas:** edite o draft nativo do `MonitorService`, aplique e confirme em
  até 15 segundos. O timeout reverte; **Manter** persiste pelo writer
  Hydra-owned de `outputs.toml`. Não é possível avançar com alterações
  pendentes, rollback incompleto ou falha de persistência.
- **Seu estilo:** a seleção altera a paleta da shell em memória, sem gravar
  preferências nem regenerar templates externos a cada preview. Cores do
  papel de parede usam o pipeline Material existente; fonte indisponível
  volta ao preset com aviso. A conclusão confirma pelo pipeline oficial.
- **Seus controles:** atalhos vêm do catálogo e das ações efetivas salvas.
  Escolher recomendados preserva overrides existentes; manter os atuais
  desativa provisionamento automático posterior. Ownership externo de
  `[keybinds]` é somente informativo e nunca sobrescrito.
- **Pronto:** resumo real e telemetria opcional, desativada por padrão.
  **Usar padrões e começar** escolhe Glacier Escuro/2025, cores fixas,
  integração segura e telemetria desligada; descarta apenas alterações de
  display não aplicadas, preservando configurações já confirmadas.

`settings.json` guarda `onboardingVersion` (atual: `1`). Arquivo novo mantém
`0` até concluir; encerrar a sessão antes disso reabre o fluxo completo.
Arquivo válido antigo sem esse campo migra para `1` sem onboarding obrigatório.
A confirmação aguarda reconhecimento da gravação; escolhas já persistidas
também são reconhecidas sem depender de um write idêntico do FileView.

O primeiro uso não fecha por Escape ou clique no fundo. Para rever o fluxo,
use **Configurações → Geral → Iniciar assistente de configuração**:
**Cancelar** restaura a paleta anterior e descarta o draft de display da
sessão; configurações de display já confirmadas permanecem. O aviso legado
de privacidade continua separado, com uma única etapa.

## Interação nativa Umbriel

- **Alt+Tab:** alternador Hydra em Compacto ou Carrossel, com MRU e filtros em
  **Settings → Umbriel → Alternador de Janelas**. Shift recua; soltar o
  modificador confirma; Escape cancela. Não captura thumbnails.
- Novos defaults de Alt+Tab não substituem atalhos pessoais já associados ao
  mesmo chord. **Mod+Tab** continua associado aos scratchpads.
- **Digitar na Overview:** abre o Launcher com a query inicial no output focado.
  Os badges nativos têm prioridade: para usar a captura, desative **Atalhos de
  janelas** no grupo Visão Geral e salve. Configuração externamente proprietária
  ou alterações nativas ainda não salvas também suspendem a captura.
- Ao entrar na Overview, painéis, popups e Edge Shelf são recolhidos. O Launcher
  aberto pela Overview fecha junto com ela; o Launcher normal não ganha esse
  ownership.
- O indicador de submap mostra somente o nome do modo ativo, sem timeout ou
  tecla de saída presumida. Seu toggle fica em **Interação Hydra**.

Para executar um checkout manualmente, compile primeiro a ponte Qt/Wayland:
`bash Scripts/dev/build-native.sh`. Installer e preview fazem esse build.

## Compartilhamento de tela

Em **Settings → Umbriel → Compartilhamento**, habilite **Usar seletor da
Hydra**. O portal oficial chama `Scripts/python/hydra_share_picker.py`, que
conversa por IPC e socket privado com a shell já aberta. O seletor usa
`SmartPanel` acoplado ao centro-esquerda da moldura em Framed; monitores exibem
metadados, janelas exibem ícone/título/app_id, sem streaming de previews.
Setas navegam, Espaço seleciona, Enter confirma e Escape cancela. Seleções
múltiplas são oferecidas somente quando solicitadas pelo portal.

O helper descobre o picker oficial instalado. Falha de abertura, conexão
perdida ou ausência de heartbeat da Hydra encaminha o stdin original ao
fallback. Cancelar a request encerra o painel e limpa o socket temporário.
No fallback, o cancelamento sinaliza apenas o filho criado pelo helper, nunca
grupos de processos ou serviços da sessão gráfica.
Nenhum processo implementa captura ou protocolo de portal próprio.

O toggle altera apenas `screencast.chooser_cmd` em
`$XDG_CONFIG_HOME/xdg-desktop-portal-umbriel/config.toml`, atomicamente e sem
reescrever outras opções/comentários. O valor anterior fica registrado em
`$XDG_STATE_HOME/hydra/portal-picker.json` e é restaurado ao desativar, desde
que não tenha sido alterado externamente. O portal aplica hot reload; não é
reiniciado. **Confirmar antes de trocar a fonte** usa o include Umbriel já
validado pela Hydra e mantém a proteção nativa habilitada por padrão.

O clique esquerdo no indicador de screen sharing abre controles ancorados
ao widget; o direito mantém as configurações. PipeWire continua sendo a
fonte de atividade de mic/câmera/tela. Eventos Umbriel representam o **último
comando**, não confirmam sessão ativa nem fonte aplicada. A versão atual não
informa capability single-source/changeable: os controles ficam desabilitados
com explicação, sem heurísticas. As ações nativas continuam disponíveis pelos
atalhos da Umbriel. `screencast-clear` pausa a transmissão; não encerra a sessão.
Seguir janelas pode expor outra janela ao trocar foco; não há `no_screen_share`.
Portal Screenshot e Color Picker não fazem parte desta integração.

O indicador acompanha **fontes de captura ativas**, não o botão de gravação do
OBS: uma fonte usada no preview já pode ativá-lo. Nós e links são acompanhados
para receber as mudanças de estado do PipeWire; a classificação usa a
propriedade textual `media.class`, não os flags numéricos de tipo do Quickshell.

---

## Atualizando de uma instalação pré-rebrand (Noctalia)

O estado em disco mudou de nome junto com a shell:

| Antes | Agora |
| --- | --- |
| `~/.config/noctalia` | `~/.config/hydra` |
| `~/.cache/noctalia` | `~/.cache/hydra` |
| `~/.config/hypr/noctalia` | `~/.config/hypr/hydra` |
| `NOCTALIA_*` (env) | `HYDRA_*` |

Antes de subir a shell, execute manualmente
[`Scripts/bash/migrate-noctalia-config.sh`](./Scripts/bash/migrate-noctalia-config.sh):
ele renomeia esses diretórios e reescreve as chaves de
marca em `settings.json` (`noctaliaPerformance`, `showNoctaliaPerformance`,
`followNoctaliaPerformanceMode`, widget `NoctaliaPerformance`, ícone `noctalia`,
esquema `Noctalia (default)`), guardando um backup `settings.json.pre-hydra.bak`.
É idempotente — rodar de novo não faz nada. Para migrar na hora, sem relogar:

```bash
~/.config/quickshell/hydra-shell/Scripts/bash/migrate-noctalia-config.sh
```

Os arquivos de tema já gerados dentro de configs de terceiros (kitty, foot,
alacritty, GTK…) mantêm o nome antigo até os templates serem aplicados de novo
(troque o esquema de cores ou rode `Scripts/bash/template-apply.sh`).

---


## O que é diferente do Noctalia

- **Uma fonte de estado Umbriel**: barra, Taskbar, Dock, Launcher e painéis usam a fachada `CompositorService → UmbrielService`.
- **Screen Toolkit nativo**: anotação, OCR, leitor de QR/código de barras, seletor de cores, gravação de tela.
- **Widgets extras**: Tamagotchi de barra, controle do OBS, gerenciador de dispositivos USB, indicador de privacidade, OSD de teclas pressionadas.
- **Integração com Umbriel**: catálogo de atalhos da Hydra, ações nativas do compositor e editor com validação e gravação segura.
- **Launcher com Shelly**: badges e informações de pacote reativas, sem reconstruir a lista ou perder scroll, seleção e painel contextual.

## Launcher e efeitos visuais

A página inicial do Launcher reúne banner com wallpaper e saudação, pesquisa
única, filtros de categorias com ícones Material 3 coloridos, pastas, acesso a
Todos os apps, Fixados e Recentes. O layout adapta largura e altura à tela,
à escala e à densidade configuradas. Os modos centralizado e flutuante continuam
disponíveis; no modo Emoldurado, o painel mantém o acoplamento ao centro inferior
da moldura. O Overlay reutiliza o mesmo núcleo e mantém seu posicionamento próprio.
As pastas usam uma faixa horizontal com aproximadamente quatro cards e um
preview do próximo no desktop. Wheel vertical sobre essa faixa move os cards
apenas enquanto há conteúdo naquela direção; nos limites, libera o scroll da página.
Não há deslocamento automático dos cards.

A pasta selecionada recebe destaque tonal, contorno e chevron de expansão.
Seu conteúdo ocupa uma seção no fluxo da Home, abaixo da faixa de pastas:
nunca alterna entre posições acima/abaixo do card nem cobre o banner.
O conector tonal acompanha o card de origem, inclusive após reconstruções do modelo.
Cards internos mostram ícone próprio, nome e descrição; coleções maiores têm
scroll interno. Em telas pequenas, a página revela o conteúdo expandido por
scroll, mantendo a relação geométrica com a faixa. A abertura/saída e o scroll
respeitam os controles globais de animação e desempenho.
Em telas com menos de 800 pixels lógicos de altura, abrir uma pasta omite
temporariamente o banner para preservar o card de origem e a área de aplicativos;
o banner retorna ao recolher a pasta.
Os previews das pastas e os ícones fixados acompanham a densidade escolhida.
Fixados e Recentes compartilham a altura quando estão lado a lado, sem limitar
o conteúdo quando empilhados. O feedback de pressão usa escala discreta e
é desativado com as animações globais.

**Todos os apps** abre um catálogo alfabético com cabeçalho, navegação lateral
quando há largura, filtros, descrições e índice de letras. Os cards se reorganizam
em três, duas ou uma coluna no modo Grade; Colunas limita a duas e Lista usa uma coluna. A ordem alfabética do
catálogo não altera a preferência de frequência usada na pesquisa e nos previews.
A barra superior oferece seleção direta entre Grade, Colunas e Lista.
A navegação lateral usa superfície opaca, marcador de seleção e contadores;
subtítulos podem quebrar linha em vez de desaparecer por truncamento.
As ações de aplicativo expandem abaixo da linha correspondente, mantendo o
aplicativo original como alvo. **Todas** restaura a Home quando já está nela;
no catálogo, seleciona todos os aplicativos. Digitar ativa a pesquisa global,
incluindo os provedores existentes; limpar retorna à visualização anterior.
**Ctrl+K**, indicado no campo vazio quando há espaço, retorna o foco à pesquisa. Escape desfaz uma camada por vez:
editor, confirmação/propriedades/ações, pesquisa, subpasta, pasta, catálogo e painel.

As pastas inteligentes são derivadas das categorias XDG: Ferramentas,
Produtividade, Criatividade, Jogos, Social e Mídia. Social não inclui browsers
ou Network automaticamente. Os quatro previews priorizam frequência de uso.
Pastas pessoais ficam em `appLauncher.userFolders`, com `id`, `name`, `icon`
e `apps`; `children` contém subpastas manuais com os mesmos campos, limitadas a
um nível. Crie subpastas na pasta expandida e associe apps pelo menu
**Adicionar à pasta**. Renomear mantém referências de apps ausentes;
excluir uma subpasta retorna ao pai, excluir o pai recolhe a surface.
Clique direito/Menu no card permite renomear, trocar ícone ou excluir com
confirmação. Apps ausentes ficam invisíveis sem apagar suas referências.

Em Settings → Launcher, **Pastas** oferece os ícones Material 3 coloridos da
Hydra (`NColorIcon`/`ColoredIcons`, os mesmos de Configurações) ou os ícones do
tema do sistema (`Quickshell.iconPath`, com fallback Hydra). O tamanho principal
continua configurável de 24–48 px (default 32 px); previews continuam com 24 px.
Ícones próprios de aplicativos instalados não são substituídos pela arte Material.
**Density** controla largura, espaçamento, padding e alturas das novas
surfaces, sem zoom de fontes e sem sobrescrever o tamanho escolhido do ícone.
O Hero conserva seu ajuste próprio de altura.

O texto do Hero possui apenas **Claro/Escuro**, sem scrim ou detecção de
wallpaper. Valores antigos de Auto migram para Claro. Blur possui intensidade
0–100% (default 50%), independente do overlay. O output é um `MultiEffect`
com source capturada e escondida por `ShaderEffectSource`, máscara arredondada
e blur máximo de 32 px; o modo de desempenho desativa o desfoque.

Recentes lê `$XDG_DATA_HOME/recently-used.xbel` (fallback `~/.local/share`) por
um helper Python assíncrono com parser XML estrutural, filtrando arquivos
ausentes, URIs remotas e entradas privadas. Sem documentos válidos, exibe o
MRU da Hydra, limitado a 24 apps com timestamp. **Limpar** esvazia esse MRU e
grava um cutoff local para documentos em `ShellState`; nunca altera o XBEL
compartilhado. Apps que não registram atividade no XBEL não contribuem para
esse histórico de arquivos.

Em **Settings → Launcher → Hero / Capa**, configure a fonte da imagem, altura,
escurecimento, contraste do texto, resumo contextual, rotação automática e blur.
**Claro** e **Escuro** escolhem o foreground do Hero. Dots clicáveis, swipe
horizontal e wheel com cooldown de 220 ms controlam as páginas; página única
não captura wheel. A rotação é opcional e desativada por padrão; pausa durante
hover/interação e não roda com a Home oculta, animações desativadas ou modo de
desempenho. O blur também é desativado no modo de desempenho. Não há Media
Player nem nova fonte de calendário.

O Launcher usa os comandos granulares de update do Shelly 3.1.6 para pacotes de
repositório, AUR e Flatpak. AppImage só permite upgrade global nessa versão:
a ação informa explicitamente **Atualizar todos os AppImages gerenciados**.
A remoção nativa exige o proprietário ALPM do arquivo `.desktop` efetivamente
selecionado por XDG; executáveis e aplicações locais não viram nomes de pacote.
Flatpaks são identificados pelos argumentos de `flatpak run` e pela lista instalada.

O cache de updates fica em `$XDG_CACHE_HOME/hydra/shelly-updates.json` (fallback
XDG padrão), respeitando `HYDRA_CACHE_DIR`. Guarda apenas schema, timestamp e
metadata, com validade de 30 minutos. Um cache expirado continua exibindo badges
durante o refresh; dados inválidos são ignorados. O próximo scan respeita o tempo
restante do cache carregado, não adiciona outros 30 minutos no startup. O scanner
é compartilhado pela shell, não reinicia a cada abertura do Launcher e é
cancelado/recolhido antes de uma operação de pacote. Espera, operação em curso e
falhas têm feedback visual. Pedidos de reabertura são consumidos sem recriar um
painel já aberto; remoções concluídas não reabrem o app removido.

O blur Umbriel usa a cena corrente (`blur_optimized = false`) e máscara alpha
`0.5` para excluir a franja da sombra cliente; pixels abaixo desse alpha não
recebem blur. Sombras e políticas de opacidade continuam intactas. A costura de
reveal só aparece durante a transição geométrica, nunca no painel aberto estável.

No Launcher, posição do teclado, hover do ponteiro e alvo do menu contextual são
estados independentes: movimento real do ponteiro muda apenas o feedback sutil;
o destaque tonal principal do item anterior sai imediatamente.

Regressões: `python3 -m unittest discover -s Scripts/python/tests -v`.
Os testes nativos exigem Umbriel, Quickshell e D-Bus; usam XDG/bus privados e
fixtures de Shelly/ALPM, sem instalar ou remover pacotes reais.

## Dashboard e Tray

As engrenagens de Bluetooth e Rede abrem listas compactas dentro do card Quick
Actions: cabeçalho e seletor Wi-Fi/Ethernet ficam fixos enquanto dispositivos
e redes rolam; estados conectados usam tons da paleta, inclusive Classic e
Tinted. Voltar retorna aos controles sem fechar a Dashboard. A engrenagem do
microfone e os widgets de volume abrem os detalhes de áudio da própria
Dashboard. DND e limpar notificações ficam apenas em
Notifications; Quick Actions usa Luz Noturna quando `wlsunset` está disponível.
O card de volume tem o título público **Áudio**, mantendo o ID interno
`system-controls` para preservar configurações existentes.

A lista de volumes de aplicativos acompanha os streams de reprodução PipeWire
e usa metadados da aplicação, não o nome do dispositivo de saída. O menu de
itens da Tray é uma página do drawer acoplado à barra: largura/altura acompanham
o conteúdo e só o excedente rola; Voltar retorna da pilha de submenus sem
recriar seus modelos QsMenu. Os outros menus contextuais ainda usam a
janela genérica. Painéis legados de Bluetooth, Rede e Áudio permanecem nos
arquivos até confirmar paridade funcional e ausência de consumidores.

### Tempo de Tela

A terceira página do card de clima/calendário mostra **Uso de tela**: total de
hoje, atividade dos últimos sete dias e aplicativos mais usados. A lista rola
dentro do espaço do card; a seta abre os detalhes, com períodos de **Hoje,
3, 7 e 14 dias**, média diária, distribuição por hora e ranking com ícones.
Voltar retorna à Dashboard sem encerrar o rastreamento.

`Services/System/ScreenTimeService.qml` é inicializado uma vez pela shell e
acompanha o foco pelo `CompositorService`, mesmo com a Dashboard fechada.
Bloqueio, Visão Geral e ausência de janela válida pausam a contagem.
Após **120 segundos sem entrada**, o monitor nativo de inatividade desconta
o trecho inativo recente dos aplicativos e horários correspondentes.
Sem suporte ao protocolo nativo de idle, essa detecção não fica disponível;
as demais condições de pausa continuam funcionando.

O histórico fica em `$XDG_STATE_HOME/hydra/screen-usage.json` (por padrão,
`~/.local/state/hydra/screen-usage.json`), com gravação atômica periódica,
retenção de **30 dias** e divisão dos intervalos entre horas e datas.
O primeiro carregamento migra o histórico dos caches antigos da Hydra ou
`raell-dashboard`, sem apagar os arquivos de origem. A interface usa os
mesmos dados nas variantes Material 3 e Tinted Glass.

Regressões nativas isoladas:
`python -m unittest Scripts.python.tests.test_screen_time_runtime -v`
(requer `umbriel`, `qs`, `dbus-daemon` e `kitty`).

## Configurações → Umbriel

A página Umbriel reúne **Atalhos**, **Visão Geral** e **Cantos Ativos** em um
scroll único. Os chips superiores abrem o grupo correspondente e saltam até ele;
os cards também podem ser expandidos individualmente. A expansão permanece
durante a navegação no Settings. **Ctrl+Tab** e **Ctrl+Shift+Tab** alternam as
categorias; Tab/Shift+Tab percorrem os controles e Enter/Espaço acionam
chips/cards. Resultados da busca global abrem seu grupo antes de destacar o campo.

Os grupos e controles usam superfícies tonais do tema Material da Hydra, sem
bordas permanentes. A lista de atalhos destaca cada linha e mostra a combinação
original apenas quando ela foi alterada. Cantos Ativos organiza os quatro cantos
em duas colunas ou uma em espaço estreito; cada ação exibe um resumo compacto e
abre a busca e a entrada avançada somente quando necessário.

O ícone da categoria usa o glifo Tabler `app-window` já empacotado pela Hydra:
o glifo oficial Umbriel `U+F066` existe apenas na fonte personalizada da
Noctalia V5, e a Hydra não distribui uma fonte adicional por um único ícone.

O editor de atalhos mantém o catálogo da Hydra em
`Scripts/python/umbriel_keybinds.py`. Qualquer atalho original pode editar
combinação, tipo, ação e opções; **Restaurar** em uma linha remove todos os seus
overrides, enquanto **Restaurar padrões** zera overrides e atalhos personalizados
(é preciso salvar). O estado V1 (`rebinds`) é migrado para V2 (`overrides`) sem
apagar os personalizados. **Reverter** descarta edições ainda não salvas.
O seletor pesquisável consulta as ações da versão instalada via
`umbriel msg --help`; aplicativos instalados vêm das entradas `.desktop` e são
executados via `gtk-launch <id>`. **Executar comando** mantém a edição avançada.

O catálogo provisionado fica em
`~/.config/umbriel/hydra/keybinds.toml`, incluído por
`~/.config/umbriel/config.toml`; overrides e atalhos personalizados ficam em
`hydra/keybinds.json`. O gerador preserva `hydra-default` e scratchpads do
Edge Shelf. Se `[keybinds]` existir no arquivo principal ou em outro include,
o editor recusa substituir o atalho do usuário. O provisionamento seguro pode
ser repetido com `python3 Scripts/python/umbriel_keybinds.py provision`.

Visão Geral edita os campos nativos `zoom`, fatores de rolagem, blur,
wallpaper e teclas/indicadores de atalhos. Cantos Ativos edita ativação,
atraso e ação para os quatro cantos. Ambas as seções compartilham um draft
com **Salvar**/**Reverter**; o arquivo gerenciado é
`~/.config/umbriel/hydra/settings.toml`, via include opcional. Se
`[overview]` ou `[hot_corners]` estiverem no `config.toml` ou em includes
pessoais, os controles ficam bloqueados e indicam o arquivo conflitante;
a Hydra não sobrescreve as preferências existentes. Configurações da própria
shell para a Overview, como ocultar a barra, continuam em suas páginas originais.
Mudanças externas após abrir o editor são detectadas no salvamento; recarregue
a página para incorporá-las antes de salvar novamente.

### Configuração nativa da sessão

Um processo `umbriel subscribe workspaces,windows,overview,keyboard_layout`
consome snapshots completos. IDs de workspace são opacos; o monitor focado vem
do workspace focado, inclusive quando vazio. Queries de outputs ocorrem no startup,
quando aparece um output desconhecido e após alterações feitas pela Hydra, sem polling.

Arquivos gerenciados ficam em `$XDG_CONFIG_HOME/umbriel/hydra/`:
`keybinds.toml`, `settings.toml`, `outputs.toml`, `visual.toml`, `theme.toml`
e, quando gerado, `cursor.toml`. Includes pessoais são preservados;
`settings.toml`, visual/tema/outputs usam includes opcionais.
O candidato completo é validado com `umbriel config validate -c ...`
antes da troca atômica e de `umbriel msg config-reload`; se validar ou recarregar
falhar, o conteúdo anterior é restaurado.

A aba **Tela → Arranjo de Monitores** usa outputs, modos e escalas reais da
Umbriel. Mantém confirmação e rollback do layout. O template Umbriel consome
roles já resolvidos de Material/Classic/Tinted; não altera o engine de paletas.

**Blur por trás** continua controlando a opção da Hydra. Regras específicas
casam background/popupmenu/dock/notificações/OSD/toast/launcher-overlay e
`hydra-show-keys`; o Dock usa nomes de outputs exatos para excluir peek/indicator.
A Settings usa app-id e título exatos. Wallpaper, exclusões, sensores e ferramentas
de screenshot nunca entram nessas regras. A avaliação visual no desktop instalado
é separada da validação headless e exige autorização de deploy.


## Edge Shelf (Umbriel)

Em **Configurações → Barra → Edge Shelf**, ative a prateleira com a barra
**Emoldurada**. Ela fica oculta em outros estilos sem apagar os favoritos.
Adicione ou remova apps pelo menu de contexto do Launcher; reordene ou remova
em Configurações, onde cada app reúne ícone, nome, identificação e ações compactas.
Na moldura esquerda, passe o cursor para revelar uma deformação suave da própria
Frame, com um chevron discreto; hover não abre a prateleira. Clique ou arraste-o
brevemente para a direita para expandir essa mesma superfície e abrir. O botão **+** abre o
Launcher. Escape, clique fora ou outro clique no handle fecham a prateleira.

O clique num app adota sua única janela existente ou lança uma nova instância.
Com várias janelas, escolha explicitamente uma no menu junto ao ícone. A Hydra
usa um scratchpad Umbriel `hydra-edge-<appId>` por favorito; antes de remover o
favorito, devolve suas janelas ao workspace normal. O scratchpad convencional
`hydra-default` e seus atalhos continuam separados. A posição da janela
invocada segue o comportamento nativo do Umbriel, sem alinhamento X/Y forçado.

---

## Superfícies Tinted

Em **Configurações → Esquema de cores → Cores**, ative cores do papel de
parede e escolha **Clássico** ou **Tinted** junto ao método de geração.
O padrão continua **Clássico**; Tinted é um pós-processamento que mistura
sutilmente a primária nas superfícies, antes dos templates da Hydra e dos apps.
A troca regenera `colors.json` e anima a UI sem reiniciar a shell.

Tinted atua em `tonal-spot`, `content`, `expressive`, `fidelity`, `neutral`,
`m3-vibrant`, `fruit-salad` e `rainbow`; `monochrome` permanece neutro.
Os métodos Wallust-like `vibrant`, `faithful`,
`dysfunctional` e `muted` mantêm suas superfícies originais, sem mapear
intensidades Material não equivalentes. Temas predefinidos e JSON importados
não são tingidos.

O modelo `smart` usa o critério do Studio: média de
`max(R,G,B) - min(R,G,B)` normalizada ≤ 0,035 escolhe Monochrome; acima disso,
escolhe Content. A mesma análise protege Tinted em imagens quase monocromáticas.
Imagens usam thumbnail RGBA Triangle de até 128px,
ignorando pixels totalmente transparentes; vídeos usam o frame representativo
já extraído pela Hydra. O redimensionador é ImageMagick, não a crate Rust
`image`; amostras no limiar podem diferir entre os decoders.

O processor aceita `--surface-style classic|tinted`. Os cinco containers de
superfície e os containers primário, secundário e terciário, com seus respectivos
foregrounds, passam explicitamente para `colors.json` em ambos os estilos.
`mSurfaceVariant` usa o papel Material `surface_variant`, não `surface_container`.
JSONs antigos e temas autorados sem esses campos preservam os blends legados;
trocar de uma paleta moderna para um tema antigo também limpa os roles opcionais.

A UI usa a mesma hierarquia em Clássico e Tinted: frame/barra em container baixo,
painéis em container, grupos/NBox e superfícies flutuantes em container alto,
controles elevados/hover em container máximo e seleção em containers de accent.
Ações primárias mantêm `primary/on_primary`; scrims e transparência configurável
continuam independentes dessa hierarquia.

Em **Wallpaper → Paleta de Cores**, a receita contextual combina o arquivo
selecionado, modelo, Material Spec, até quatro seeds ranqueadas e Classic/Tinted.
Trocar a receita recalcula a base e descarta edits manuais; Reset restaura a base
gerada. O mock preview acompanha essa paleta sem aplicar o tema à sessão.

O cálculo via `previewWallpaperPalette(path, recipe, callback)` é read-only.
Preview ao vivo altera temporariamente `colors.json`; Cancel restaura todos os
roles anteriores. Salvar mantém ambas as variantes e as cores ANSI. “Usar receita
no wallpaper ativo” persiste a receita somente quando a imagem dirige as cores
globais; candidates não alteram a sessão sem Preview ou Save.

`--seed-index N` escolhe uma seed Material; valores inválidos usam índice 0.
`--material-spec 2025|2021` controla o backend depois da seleção da seed, antes
do Tinted e dos templates. O padrão é **2025**: Tonal Spot, M3 Vibrant,
Expressive e Neutral usam os construtores reais de
[materialyoucolor](https://github.com/T-Dynamos/materialyoucolor-python), com
`spec_version="2025"` e plataforma `phone`. Não há download durante geração.
O caminho **2021** preserva o engine Hydra já validado; Content, Fidelity,
Fruit Salad, Rainbow, Monochrome e métodos Hydra também o mantêm quando 2025 é
selecionado. Smart mantém seu seletor Content/Monochrome e usa esse fallback.
O preview informa separadamente o spec solicitado e o efetivo.

Os mesmos seletores estão em **Configurações → Cores** e na receita contextual.
Favoritos novos guardam modelo, estilo, seed e spec; antigos sem spec usam 2021
para preservar sua aparência, sem seed usam 0 e sem estilo mantêm o atual.
`m3-vibrant` continua separado da heurística Hydra legada `vibrant`.
O backend 2025 recebe contraste neutro; reduções internas de contraste são
limitadas a zero. Não há sliders Contrast/Chroma/Tone nesta UI.

Instalações Arch precisam de `python-materialyoucolor3 >= 3.0.2` (não v2),
inclusive com `--skip-optional`. Nix empacota `materialyoucolor 3.0.4` com hash
fixo no runtime e no devShell. Em um venv de desenvolvimento, instale
`Scripts/python/requirements.txt`; sem a dependência, pedir 2025 falha
explicitamente, não substitui silenciosamente o spec por 2021.

---

## Templates de aplicativos

Ative as integrações em **Configurações → Cores → Templates**. Os templates
recebem a paleta final de wallpaper (Material 2021/2025, Classic/Tinted) ou as
cores autorais do esquema predefinido. Disponibilizar o arquivo não muda
automaticamente a preferência de tema do aplicativo.

| Aplicativo | Arquivo gerado / como usar |
| --- | --- |
| Discord | Midnight (`hydra.theme.css`), Material (`hydra-material.theme.css`) e System24 (`hydra-system24.theme.css`) na pasta `themes` de cada cliente detectado; escolha o estilo no cliente. Inclui Legcord e Vesktop Flatpak (`dev.vencord.Vesktop`). |
| Heroic | `heroic/themes/hydra.css` no config nativo ou `~/.var/app/com.heroicgameslauncher.hgl/config`; selecione Hydra no Heroic. O CSS permanece restrito a `body.hydra`. |
| Steam | `steamui/skins/Material-Theme/css/main/colors/matugen.css` dentro de `~/.steam/steam` ou `~/.var/app/com.valvesoftware.Steam/.local/share/Steam`. Requer a skin Material-Theme já instalada; não instala a skin/Millennium. |
| OBS Studio | `obs-studio/themes/hydra.obt` no config nativo ou `~/.var/app/com.obsproject.Studio/config`. |
| Prism Launcher | `$XDG_DATA_HOME/PrismLauncher/themes/Hydra/theme.json` ou `~/.var/app/org.prismlauncher.PrismLauncher/data/PrismLauncher/themes/Hydra/theme.json`; escolha Hydra em **Settings → Launcher → User Interface → Colors** e reinicie o Prism. |
| Fastfetch | `$XDG_CONFIG_HOME/fastfetch/themes/hydra.jsonc`; preset de cores para `fastfetch --config "${XDG_CONFIG_HOME:-$HOME/.config}/fastfetch/themes/hydra.jsonc"`. Não modifica `config.jsonc` e não pressupõe um include inexistente. Para manter módulos personalizados, use as seções `logo`/`display` geradas na sua própria configuração. |
| Claude Code | `~/.claude/themes/hydra.json`; escolha **Hydra** em `/theme` numa versão com suporte a temas customizados. O watcher do Claude recarrega o arquivo. Requer o diretório `~/.claude` já inicializado. |
| OpenCode | `$XDG_CONFIG_HOME/opencode/themes/hydra.json`, com variantes dark/light; escolha `hydra` em `/theme`. |
| tmux | `$XDG_CONFIG_HOME/tmux/themes/hydra.conf`; adicione `source-file "${XDG_CONFIG_HOME:-$HOME/.config}/tmux/themes/hydra.conf"` ao seu `tmux.conf`. Na geração, o hook recarrega o servidor corrente (`TMUX`) ou o padrão, apenas se houver sessão; `-N` impede iniciar servidor. Não enumera sockets personalizados. |
| Fcitx5 | `$XDG_DATA_HOME/fcitx5/themes/hydra/theme.conf`; selecione Hydra nas opções de **Classic User Interface** do `fcitx5-configtool`. O hook opcional usa `fcitx5-remote --check -r`, somente em uma instância existente, sem alterar suas preferências ou reiniciar a sessão. |

Os caminhos XDG acima usam os defaults `~/.config`, `~/.local/share`,
`~/.local/state` e `~/.cache` quando a variável correspondente está ausente,
vazia ou relativa. O renderer expande apenas um token inicial completo
(`$XDG_CONFIG_HOME`, `$XDG_DATA_HOME`, `$XDG_STATE_HOME`, `$XDG_CACHE_HOME`)
e `~`, sem executar shell. Caminhos Flatpak ficam fixos no sandbox do app.

No registry, um output pode declarar `requiresPath`; ele vira `requires_path`
no TOML. Se o caminho não existe, o renderer ignora aquele output antes de
criar diretórios ou executar hooks. Native e Flatpak são avaliados
independentemente. Steam exige a pasta da skin; Heroic, OBS, Prism e os
clientes Discord exigem suas pastas já inicializadas. Outputs sem guard
continuam criando os diretórios necessários quando habilitados.

Os novos arquivos são mappings próprios da Hydra baseados nos formatos
documentados de [Prism](https://prismlauncher.org/wiki/getting-started/change-themes/),
[Fastfetch](https://github.com/fastfetch-cli/fastfetch/wiki/Configuration),
[Claude Code](https://code.claude.com/docs/en/terminal-config#custom-themes),
[OpenCode](https://opencode.ai/docs/themes/),
[tmux](https://man.openbsd.org/tmux) e
[Fcitx5](https://github.com/fcitx/fcitx5/blob/master/src/ui/classic/theme.h).
Nenhum template comunitário sem licença foi copiado.
System24 usa o layout CSS remoto do [refact0r](https://github.com/refact0r/system24)
(MIT), com aviso/licença preservados no template, sem logo da Noctalia.
Essa importação requer acesso à rede, como os estilos Discord existentes.
Não há nova dependência Python; tmux e `fcitx5-remote` são opcionais para reload.

### Templates avançados (Fase 2)

| Aplicativo | Arquivo gerado / ativação |
| --- | --- |
| Neovim | `$XDG_CONFIG_HOME/nvim/lua/hydra-colors.lua`; adicione `require('hydra-colors')` ao seu `init.lua`. Exige config do Neovim já existente. Usa ANSI16 e highlights nativos, sem plugin Base16/DMS/IPC. O módulo observa somente sua própria pasta/arquivo e recarrega as instâncias que o carregaram; não envia sinais a outros Neovims. |
| Zellij | `$XDG_CONFIG_HOME/zellij/themes/hydra.kdl`; selecione `theme "hydra"` no seu config. Formato agrupado KDL atual; o config principal não é editado. |
| Antigravity CLI | Integração **Terminal**, conforme o contrato atual: mantém a receita em `$XDG_CACHE_HOME/hydra/antigravity.json` e altera somente `colorScheme` para `terminal` em `~/.gemini/antigravity-cli/settings.json` já existente. Usa as cores do terminal tematizado pela Hydra. Chaves desconhecidas são preservadas; se o valor já é `terminal`, nenhum byte/mtime é alterado. Não usa os antigos `customThemeSeeds*` nem inventa um tema customizado que o CLI atual não suporta. |
| Codex | `$CODEX_HOME/themes/hydra.tmTheme` (fallback `~/.codex/themes/hydra.tmTheme`); escolha Hydra em `/theme`, ou selecione `tui.theme = "hydra"` manualmente. Requer home do Codex inicializado. TextMate próprio, sem editar `config.toml`. |
| Obsidian | `hydra.css` em `.obsidian/snippets` de cada vault registrado e existente. Descobre apenas manifests nativos/Flatpak (`obsidian/obsidian.json`), sem varrer HOME. Ative Hydra em **Appearance → CSS snippets** em cada vault. Não altera plugins, Markdown ou `appearance.json`. Pastas de configuração customizadas sem `.obsidian` não são inferidas. |
| Bat | `$BAT_CONFIG_DIR/themes/Hydra.tmTheme` (fallback `$XDG_CONFIG_HOME/bat/themes/Hydra.tmTheme`); use `bat --theme Hydra` ou configure o tema manualmente. O hook opcional `bat cache --build` é assíncrono. |
| Fzf | `$XDG_CONFIG_HOME/fzf/hydra.sh` para bash/zsh e `hydra.fish` para fish. Faça `source` manualmente; os fragments acrescentam cores a `FZF_DEFAULT_OPTS`, preservando as opções existentes. Nenhum dotfile é editado. |
| Inkscape | `inkscape/ui/hydra-colors.css` no config nativo ou `~/.var/app/org.inkscape.Inkscape/config`. Acrescenta somente um import em `ui/user.css`, preservando o conteúdo anterior. Exige config do aplicativo já existente. |
| GIMP 3 | `GIMP/3.0/hydra-colors.css` ou `GIMP/3.2/hydra-colors.css`, no config nativo/Flatpak (`org.gimp.GIMP`), somente para versões inicializadas. Acrescenta import em `gimp.css`; não altera brushes, plugins, layouts ou imagens. Não suporta GIMP 2.10. |

A camada ANSI é derivada **depois** de Classic/Tinted, somente na entrada do
renderer. O JSON público da paleta e os roles Material originais permanecem
intactos. Há `terminal_foreground`, `terminal_background`, as variantes
`terminal_normal_*`/`terminal_bright_*` para black/red/green/yellow/blue/magenta/
cyan/white, além de cursor e seleção. Valores ANSI autorais de esquemas
predefinidos têm precedência. A derivação usa HCT harmonizado com os acentos
atuais e ajuste de contraste; não substitui os algoritmos Material ou Tinted.

```text
{{ colors.terminal_normal_red.default.hex }}
{{ colors.terminal_normal_blue.light.hex_stripped }}
{{ colors.terminal_normal_green.dark.rgb }}
{{ colors.terminal_normal_red.default.hex | rotate_hue 30 }}
```

`rotate_hue` é relativo, com ângulos positivos/negativos módulo 360 em HSL.
`set_hue` continua absoluto. No registry, `hookAsync` opcional gera
`hook_async = true` para o **post-hook**; o default é síncrono e pre-hooks
continuam síncronos. Os filhos não herdam pipes de captura que bloqueariam a
paleta. Obsidian usa `postProcessOnUnchanged`/`hook_on_unchanged` porque um novo
vault registrado precisa receber o snippet mesmo sem mudança nas cores.
Na CLI, use `--both --default-mode dark|light` para templates dual-mode como
Obsidian, que referenciam `.dark` e `.light` no mesmo arquivo. `--mode`/`--light`
selecionam um único payload; nesse caso, `{{mode}}` acompanha o modo gerado.

Os helpers escrevem atomicamente, mantêm permissões e não reescrevem arquivos
idênticos. Destinos symlink são recusados em vez de substituir links ou atingir
arquivos não relacionados. Nenhum backup persistente novo é criado.
Ativação/seleção permanece explícita nos apps; apenas a integração Antigravity
opt-in altera seu campo oficial `colorScheme`. Reinicie Inkscape/GIMP caso o
aplicativo não recarregue seu CSS sozinho.

O export opcional MaterialFox **não foi adicionado**: o upstream depende de
seletores/variáveis internas do Firefox, sem contrato externo versionado para
este export. Pywalfox permanece a integração principal, sem mudanças em
perfis, `prefs.js` ou Native Messaging.


---

## Requisitos

- Arch Linux ou derivada (CachyOS é o alvo testado)
- Umbriel para a sessão, estados/actions nativos e configuração validada.
- Lista completa de dependências: [`DEPENDENCIES.md`](./DEPENDENCIES.md)

---

## Créditos

Este projeto é um fork do [Noctalia Shell](https://github.com/noctalia-dev/noctalia-shell) (MIT), construído sobre [Quickshell](https://quickshell.org). Ver [`CREDITS.md`](./CREDITS.md) para a lista completa de dependências e atribuições de terceiros.

## Licença

Código original sob MIT — ver [LICENSE](./LICENSE).
O port do Tinted de [Matugen Studio](https://github.com/raellx22/Matugen-Studio/blob/cad6db3b178ee73c73bbd1facb869e3aaa16e49a/src-tauri/src/commands/color.rs)
(`Scripts/python/src/theming/lib/tinted.py`) mantém GPL-2.0-or-later — ver
[LICENSE.tinted](./Scripts/python/src/theming/lib/LICENSE.tinted).
A distribuição do pipeline combinado deve respeitar os termos GPL; este port
não é uma relicença MIT do código do Studio.
