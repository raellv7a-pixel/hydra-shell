.pragma library

// Canonical Umbriel action vocabulary: [key, English title, Portuguese title, search keywords (pt/en)].
var UMBRIEL_DATA = [
  // Apps
  ["spawn", "Run a command", "Executar um comando", "run launch start execute command app application shell program iniciar abrir executar comando programa aplicativo"],
  ["spawn-floating", "Run a command in a floating window", "Executar um comando em janela flutuante", "run launch start execute command app floating window iniciar abrir executar comando flutuante janela"],
  // Screencasting
  ["screencast-clear", "Pause screencast and stop following", "Pausar o compartilhamento de tela e parar de seguir", "screencast compartilhamento de tela compartilhamento tela stop pause clear share sharing streaming capture screen parar pausar limpar compartilhar captura"],
  ["screencast-follow-output", "Follow the focused output", "Seguir o monitor em foco", "screencast follow output monitor display screen seguir compartilhamento de tela saída saida tela monitor compartilhar"],
  ["screencast-follow-stop", "Stop following and keep sharing the current target", "Parar de seguir e manter o alvo atual", "screencast compartilhamento de tela stop follow lock target parar seguir manter alvo tela"],
  ["screencast-follow-window", "Follow the focused window", "Seguir a janela em foco", "screencast compartilhamento de tela follow window share seguir janela foco compartilhar tela"],
  ["screencast-set-output", "Share an output", "Compartilhar um monitor", "screencast share output display monitor screen compartilhar compartilhamento de tela saída saida tela monitor"],
  ["screencast-set-window", "Share a window", "Compartilhar uma janela", "screencast share window capture compartilhar compartilhamento de tela janela tela"],
  // Focus
  ["column-focus-first", "Focus the first column", "Focar a primeira coluna", "focus first column leftmost beginning focar primeira coluna início"],
  ["column-focus-last", "Focus the last column", "Focar a última coluna", "focus last column rightmost end focar última coluna fim"],
  ["column-focus-tab", "Focus a tab by its position", "Focar uma aba pela posição", "focus tab index position column group focar aba posição coluna guia"],
  ["column-focus-tab-next", "Focus the next tab", "Focar a próxima aba", "focus next tab column group focar próxima aba coluna"],
  ["column-focus-tab-previous", "Focus the previous tab", "Focar a aba anterior", "focus previous tab column group focar anterior aba coluna"],
  ["output-focus-down", "Focus the output below", "Focar o monitor abaixo", "focus output monitor display down below focar saída saida monitor tela baixo"],
  ["output-focus-left", "Focus the output to the left", "Focar o monitor à esquerda", "focus output left monitor display focar saída saida esquerda monitor tela"],
  ["output-focus-next", "Focus the next output", "Focar o próximo monitor", "focus next output monitor display cycle focar próxima proxima saída saida monitor tela"],
  ["output-focus-previous", "Focus the previous output", "Focar o monitor anterior", "focus previous output monitor display cycle focar anterior saída saida monitor tela"],
  ["output-focus-right", "Focus the output to the right", "Focar o monitor à direita", "focus output right monitor display focar saída saida direita monitor tela"],
  ["output-focus-up", "Focus the output above", "Focar o monitor acima", "focus output monitor display up above focar saída saida monitor tela cima"],
  ["window-focus", "Focus a window", "Focar uma janela", "focus window reveal hidden scratchpad focar janela mostrar oculta"],
  ["window-focus-down", "Focus the window below", "Focar a janela abaixo", "focus window down column below next focar janela baixo coluna"],
  ["window-focus-last", "Focus the previously focused window", "Focar a janela focada anteriormente", "focus previous last window switch back focar anterior janela voltar"],
  ["window-focus-left", "Focus the window to the left", "Focar a janela à esquerda", "focus left window column focar esquerda janela"],
  ["window-focus-next", "Focus the next window", "Focar a próxima janela", "focus next window layout order cycle focar próxima janela ordem"],
  ["window-focus-or-output-down", "Focus down or the output below at the edge", "Focar abaixo ou o monitor abaixo na borda", "focus down output below edge window column focar baixo saída saida borda janela monitor"],
  ["window-focus-or-output-left", "Focus left or the output on the left at the edge", "Focar à esquerda ou o monitor à esquerda na borda", "focus left output edge window focar esquerda saída saida borda monitor"],
  ["window-focus-or-output-right", "Focus right or the output on the right at the edge", "Focar à direita ou o monitor à direita na borda", "focus right output edge window focar direita saída saida borda monitor"],
  ["window-focus-or-output-up", "Focus up or the output above at the edge", "Focar acima ou o monitor acima na borda", "focus up output edge window focar cima saída saida borda monitor"],
  ["window-focus-or-workspace-down", "Focus down or the next workspace at the edge", "Focar abaixo ou a próxima área de trabalho na borda", "focus down workspace area de trabalho área próxima proxima next edge window focar baixo área de trabalho borda"],
  ["window-focus-or-workspace-up", "Focus up or the previous workspace at the edge", "Focar acima ou a área de trabalho anterior na borda", "focus up workspace area de trabalho área previous edge window focar cima área de trabalho borda"],
  ["window-focus-previous", "Focus the previous window in layout order", "Focar a janela anterior na ordem do layout", "focus previous window layout order focar anterior janela ordem layout"],
  ["window-focus-right", "Focus the window to the right", "Focar a janela à direita", "focus right window column focar direita janela"],
  ["window-focus-switch-floating", "Focus the last window in the opposite floating state", "Focar a última janela no estado flutuante oposto", "focus switch floating window tile toggle focar alternar flutuante janela"],
  ["window-focus-up", "Focus the window above", "Focar a janela acima", "focus up window column above focar cima janela coluna"],
  ["window-focus-warp", "Focus a window and move the pointer to it", "Focar uma janela e mover o ponteiro até ela", "focus reveal warp cursor pointer window focar mostrar mover cursor ponteiro janela"],
  ["workspace-focus-last", "Focus the previously active workspace", "Focar a área de trabalho ativa anterior", "focus last previous active workspace area de trabalho área switch back focar anterior área de trabalho voltar"],
  // Move & size
  ["column-center", "Center the focused column", "Centralizar a coluna em foco", "center middle column viewport align centralizar coluna meio"],
  ["column-move-left", "Move the column left", "Mover a coluna para a esquerda", "move left column reorder mover coluna esquerda"],
  ["column-move-right", "Move the column right", "Mover a coluna para a direita", "move right column reorder mover coluna direita"],
  ["column-move-to-first", "Move the column to the first position", "Mover a coluna para a primeira posição", "move first column beginning reorder mover coluna primeira início posição"],
  ["column-move-to-last", "Move the column to the last position", "Mover a coluna para a última posição", "move last column end reorder mover coluna última fim posição"],
  ["column-move-to-output-down", "Move the column to the output below", "Mover a coluna para o monitor abaixo", "move column output monitor below down mover coluna saída saida abaixo monitor"],
  ["column-move-to-output-left", "Move the column to the output on the left", "Mover a coluna para o monitor à esquerda", "move column output monitor left mover coluna saída saida esquerda monitor"],
  ["column-move-to-output-right", "Move the column to the output on the right", "Mover a coluna para o monitor à direita", "move column output monitor right mover coluna saída saida direita monitor"],
  ["column-move-to-output-up", "Move the column to the output above", "Mover a coluna para o monitor acima", "move column output monitor up above mover coluna saída saida acima monitor"],
  ["layout-master-count-decrease", "Demote the last master window to the stack", "Rebaixar a última janela mestra para a pilha", "layout master count decrease demote stack window tile rebaixar mestre pilha janela"],
  ["layout-master-count-increase", "Promote the first stack window to master", "Promover a primeira janela da pilha para mestra", "layout master count increase promote stack window tile aumentar mestre promover pilha janela"],
  ["layout-scroll-down", "Scroll the strip toward its end", "Rolar a faixa para o fim", "scroll layout strip down end rolar faixa layout baixo fim"],
  ["layout-scroll-drag", "Pan the strip while the button is held", "Arrastar a faixa enquanto o botão está pressionado", "scroll drag pan layout strip rolar arrastar faixa layout"],
  ["layout-scroll-left", "Scroll the strip toward its start", "Rolar a faixa para o início", "scroll left layout strip start rolar faixa esquerda início"],
  ["layout-scroll-right", "Scroll the strip toward its end", "Rolar a faixa para o fim", "scroll right layout strip end rolar faixa direita fim"],
  ["layout-scroll-up", "Scroll the strip toward its start", "Rolar a faixa para o início", "scroll up layout strip start rolar faixa cima início"],
  ["layout-toggle-split", "Toggle the split direction", "Alternar a direção de divisão", "layout toggle split direction dwindle column dividir divisão alternar layout"],
  ["window-center", "Center the floating window", "Centralizar a janela flutuante", "window center floating align centralizar janela flutuante"],
  ["window-clear-region", "Restore the window's normal position and size", "Restaurar posição e tamanho normais da janela", "window clear region restore normal position size reset restaurar limpar região posição tamanho janela"],
  ["window-consume-from-left", "Pull the left column's window into the focused column", "Puxar a janela da coluna à esquerda para a coluna em foco", "window consume pull move left column stack puxar consumir mover esquerda coluna janela"],
  ["window-consume-from-right", "Pull the right column's window into the focused column", "Puxar a janela da coluna à direita para a coluna em foco", "window consume pull move right column stack puxar consumir mover direita coluna janela"],
  ["window-consume-left", "Stack the window into the column on the left", "Empilhar a janela na coluna à esquerda", "window consume stack left column empilhar esquerda coluna janela"],
  ["window-consume-or-expel-left", "Split the window out or stack it into the column on the left", "Separar a janela ou empilhá-la na coluna à esquerda", "window consume expel split stack left column separar empilhar esquerda coluna janela"],
  ["window-consume-or-expel-right", "Split the window out or stack it into the column on the right", "Separar a janela ou empilhá-la na coluna à direita", "window consume expel split stack right column separar empilhar direita coluna janela"],
  ["window-consume-right", "Stack the window into the column on the right", "Empilhar a janela na coluna à direita", "window consume stack right column empilhar direita coluna janela"],
  ["window-cycle-primary-extent", "Cycle the primary size presets", "Alternar predefinições de tamanho principal", "window cycle primary extent size resize presets predefinições alternar tamanho dimensão principal largura altura"],
  ["window-cycle-primary-extent-back", "Cycle primary size presets backwards", "Alternar predefinições de tamanho principal para trás", "cycle primary extent back reverse size resize presets predefinições alternar principal tamanho para trás atras"],
  ["window-cycle-secondary-extent", "Cycle the secondary size presets", "Alternar predefinições de tamanho secundário", "cycle secondary extent size resize presets predefinições alternar secundário tamanho dimensão"],
  ["window-cycle-secondary-extent-back", "Cycle secondary size presets backwards", "Alternar predefinições de tamanho secundário para trás", "cycle secondary extent back reverse presets predefinições alternar secundário tamanho para trás atras"],
  ["window-modify-height-down", "Resize the window from the bottom edge", "Redimensionar a janela pela borda inferior", "window resize height down bottom edge grow shrink redimensionar altura baixo inferior janela"],
  ["window-modify-height-up", "Resize the window from the top edge", "Redimensionar a janela pela borda superior", "window resize height up top edge grow shrink redimensionar altura cima superior janela"],
  ["window-modify-primary-extent", "Adjust the primary size by a step", "Ajustar o tamanho principal em um passo", "window modify primary extent size resize fraction ajustar redimensionar tamanho principal passo"],
  ["window-modify-secondary-extent", "Adjust the secondary size by a step", "Ajustar o tamanho secundário em um passo", "window modify secondary extent size resize fraction ajustar redimensionar tamanho secundário passo"],
  ["window-modify-width-left", "Resize the window from its left edge", "Redimensionar a janela pela borda esquerda", "window resize width left edge grow shrink redimensionar largura esquerda borda janela"],
  ["window-modify-width-right", "Resize the window from its right edge", "Redimensionar a janela pela borda direita", "window resize width right edge grow shrink redimensionar largura direita borda janela"],
  ["window-move-by", "Move the floating window by an offset", "Mover a janela flutuante por um deslocamento", "window move floating offset delta x y mover janela flutuante deslocamento posição"],
  ["window-move-down", "Move the window down or a floating window to the bottom edge", "Mover a janela para baixo ou a flutuante para a borda inferior", "window move down floating bottom edge mover janela baixo flutuante borda inferior"],
  ["window-move-left", "Move the window left or a floating window to the left edge", "Mover a janela para a esquerda ou a flutuante para a borda esquerda", "window move left floating edge mover janela esquerda flutuante borda"],
  ["window-move-or-output-down", "Move down or the column to the output below", "Mover para baixo ou a coluna para o monitor abaixo", "window move down output below column mover baixo saída saida monitor coluna"],
  ["window-move-or-output-left", "Move left or the column to the output on the left", "Mover para a esquerda ou a coluna para o monitor à esquerda", "window move left output column mover esquerda saída saida monitor coluna"],
  ["window-move-or-output-right", "Move right or the column to the output on the right", "Mover para a direita ou a coluna para o monitor à direita", "window move right output column mover direita saída saida monitor coluna"],
  ["window-move-or-output-up", "Move up or the column to the output above", "Mover para cima ou a coluna para o monitor acima", "window move up output column mover cima saída saida monitor coluna"],
  ["window-move-or-workspace-down", "Move down or to the next workspace at the edge", "Mover para baixo ou para a próxima área de trabalho na borda", "window move down workspace area de trabalho área next edge mover baixo área de trabalho borda"],
  ["window-move-or-workspace-up", "Move up or to the previous workspace at the edge", "Mover para cima ou para a área de trabalho anterior na borda", "window move up workspace area de trabalho área previous edge mover cima área de trabalho borda"],
  ["window-move-right", "Move the window right or a floating window to the right edge", "Mover a janela para a direita ou a flutuante para a borda direita", "window move right floating edge mover direita janela flutuante borda"],
  ["window-move-to", "Move a floating window to an anchored position", "Mover a janela flutuante para uma posição ancorada", "window move floating position anchor x y mover janela flutuante posição âncora"],
  ["window-move-to-output-down", "Move the window to the output below", "Mover a janela para o monitor abaixo", "window move output monitor down below mover janela saída saida monitor baixo"],
  ["window-move-to-output-left", "Move the window to the output on the left", "Mover a janela para o monitor à esquerda", "window move output left monitor mover janela saída saida esquerda monitor"],
  ["window-move-to-output-next", "Move the window to the next output", "Mover a janela para o próximo monitor", "window move output next monitor mover janela saída saida próxima proxima monitor"],
  ["window-move-to-output-previous", "Move the window to the previous output", "Mover a janela para o monitor anterior", "window move output previous monitor mover janela saída saida anterior monitor"],
  ["window-move-to-output-right", "Move the window to the output on the right", "Mover a janela para o monitor à direita", "window move output right monitor mover janela saída saida direita monitor"],
  ["window-move-to-output-up", "Move the window to the output above", "Mover a janela para o monitor acima", "window move output up above monitor mover janela saída saida acima monitor"],
  ["window-move-up", "Move the window up or a floating window to the top edge", "Mover a janela para cima ou a flutuante para a borda superior", "window move up floating top edge mover janela cima flutuante borda superior"],
  ["window-set-primary-extent", "Set the primary size fraction", "Definir a fração do tamanho principal", "window set primary extent size fraction resize definir tamanho principal fração redimensionar"],
  ["window-set-region", "Place the window in a half or quarter", "Posicionar a janela em metade ou quadrante", "window set region half quarter corner snap position tile posicionar região metade quadrante canto encaixar janela"],
  ["window-set-secondary-extent", "Set the secondary size fraction", "Definir a fração do tamanho secundário", "window set secondary extent size fraction resize definir tamanho secundário fração redimensionar"],
  ["window-swap-down", "Swap with the window below", "Trocar com a janela abaixo", "window swap down below exchange trocar janela baixo"],
  ["window-swap-left", "Swap with the window on the left", "Trocar com a janela à esquerda", "window swap left exchange trocar janela esquerda"],
  ["window-swap-next", "Swap with the next window", "Trocar com a próxima janela", "window swap next layout order exchange trocar janela próxima"],
  ["window-swap-previous", "Swap with the previous window", "Trocar com a janela anterior", "window swap previous layout order exchange trocar janela anterior"],
  ["window-swap-right", "Swap with the window on the right", "Trocar com a janela à direita", "window swap right exchange trocar janela direita"],
  ["window-swap-up", "Swap with the window above", "Trocar com a janela acima", "window swap up exchange trocar janela cima"],
  // Windows
  ["column-hide-tab-bar", "Hide the tab group bar", "Ocultar a barra do grupo de abas", "hide tab bar group column ocultar barra abas coluna guia"],
  ["column-move-tab-next", "Move the tab one place later", "Mover a aba uma posição para frente", "tab move next later column aba mover próxima ordem"],
  ["column-move-tab-previous", "Move the tab one place earlier", "Mover a aba uma posição para trás", "tab move previous earlier column aba mover anterior ordem"],
  ["column-set-display", "Show neighboring windows as tabs or stacked", "Exibir janelas vizinhas como abas ou empilhadas", "column display normal tabbed stack tabs column exibir modo abas empilhado"],
  ["column-show-tab-bar", "Show the tab group bar", "Mostrar a barra do grupo de abas", "show tab bar group column mostrar barra abas coluna"],
  ["column-toggle-tab-bar", "Show or hide the tab group bar", "Mostrar ou ocultar a barra do grupo de abas", "toggle tab bar group column alternar barra abas coluna"],
  ["column-toggle-tabbed", "Tab or stack neighboring windows", "Alternar janelas vizinhas entre abas e empilhadas", "toggle tabbed stack tabs column alternar abas empilhado coluna"],
  ["window-close", "Close the window", "Fechar a janela", "close window quit exit terminate fechar encerrar terminar janela"],
  ["window-kill", "Force-close the window's app", "Encerrar à força o aplicativo da janela", "kill force close terminate app window encerrar matar fechar forçar janela aplicativo"],
  ["window-minimize", "Minimize the floating window", "Minimizar a janela flutuante", "minimize window hide minimizar janela ocultar"],
  ["window-restore-minimized", "Restore the latest minimized window", "Restaurar a última janela minimizada", "restore minimized window restaurar janela minimizada"],
  ["window-toggle-floating", "Tile or float the window", "Alternar janela entre flutuante e lado a lado", "toggle floating tile window float alternar flutuante janela"],
  ["window-toggle-fullscreen", "Toggle fullscreen", "Alternar tela cheia", "fullscreen toggle window screen alternar tela cheia janela"],
  ["window-toggle-maximize", "Toggle maximize", "Alternar maximizar", "maximize toggle window alternar maximizar janela"],
  ["window-toggle-maximize-to-edges", "Toggle maximize to the edges", "Alternar maximizar até as bordas", "maximize edges gaps struts borders toggle window alternar maximizar bordas"],
  ["window-toggle-pinned", "Pin the window above others", "Fixar a janela acima das outras", "pin pinned always on top window fixar janela camada superior"],
  ["window-toggle-windowed-fullscreen", "Tell the window it is fullscreen without resizing", "Informar tela cheia à janela sem redimensionar", "windowed fullscreen borderless fake window toggle tela cheia janela sem borda alternar"],
  // Scratchpad
  ["scratchpad-focus-next", "Focus the next scratchpad window", "Focar a próxima janela de apoio", "scratchpad janelas de apoio janela de apoio focus next window agenda foco próxima janela"],
  ["scratchpad-toggle", "Show or hide scratchpad windows", "Mostrar ou ocultar as janelas de apoio", "scratchpad janelas de apoio janela de apoio toggle show hide window agenda alternar mostrar ocultar janela"],
  ["scratchpad-window-cycle", "Show the next scratchpad window or hide the scratchpad", "Mostrar a próxima janela de apoio ou ocultar as janelas de apoio", "scratchpad janelas de apoio janela de apoio cycle next window show hide agenda alternar próxima janela mostrar ocultar"],
  ["scratchpad-window-cycle-previous", "Show the previous scratchpad window or hide the scratchpad", "Mostrar a janela de apoio anterior ou ocultar as janelas de apoio", "scratchpad janelas de apoio janela de apoio cycle previous window show hide agenda alternar anterior janela mostrar ocultar"],
  ["scratchpad-window-show-next", "Show only the next scratchpad window", "Mostrar somente a próxima janela de apoio", "scratchpad janelas de apoio janela de apoio show next window only agenda mostrar próxima janela"],
  ["scratchpad-window-show-previous", "Show only the previous scratchpad window", "Mostrar somente a janela de apoio anterior", "scratchpad janelas de apoio janela de apoio show previous window only agenda mostrar anterior janela"],
  ["window-move-to-scratchpad", "Move the window to a scratchpad", "Mover a janela para as janelas de apoio", "scratchpad janelas de apoio janela de apoio window move send mover janela agenda"],
  ["window-restore-from-scratchpad", "Return a scratchpad window to its saved workspace", "Devolver uma janela das janelas de apoio à área de trabalho salva", "scratchpad janelas de apoio janela de apoio window restore return workspace area de trabalho área restaurar devolver janela área de trabalho"],
  ["window-toggle-scratchpad", "Move the window to or from a scratchpad", "Mover a janela para as janelas de apoio ou trazê-la de volta", "scratchpad janelas de apoio janela de apoio window toggle move send recall alternar mover janela"],
  // Workspaces
  ["column-move-to-workspace", "Move the column to a workspace", "Mover a coluna para uma área de trabalho", "column move workspace area de trabalho área send mover coluna área de trabalho"],
  ["column-move-to-workspace-next", "Move the column to the next workspace", "Mover a coluna para a próxima área de trabalho", "column move next workspace area de trabalho área mover coluna próximo próxima área de trabalho"],
  ["column-move-to-workspace-previous", "Move the column to the previous workspace", "Mover a coluna para a área de trabalho anterior", "column move previous workspace area de trabalho área mover coluna anterior área de trabalho"],
  ["window-move-to-workspace", "Move the window to a workspace", "Mover a janela para uma área de trabalho", "window move workspace area de trabalho área send mover janela área de trabalho"],
  ["window-move-to-workspace-next", "Move the window to the next workspace", "Mover a janela para a próxima área de trabalho", "window move next workspace area de trabalho área mover janela próximo próxima área de trabalho"],
  ["window-move-to-workspace-previous", "Move the window to the previous workspace", "Mover a janela para a área de trabalho anterior", "window move previous workspace area de trabalho área mover janela anterior área de trabalho"],
  ["window-move-to-workspace-silent", "Move the window to a workspace silently", "Mover a janela para uma área de trabalho silenciosamente", "window move workspace area de trabalho área silent send mover janela silencioso silenciosamente área de trabalho"],
  ["window-move-to-workspace-silent-next", "Move the window to the next workspace silently", "Mover a janela para a próxima área de trabalho silenciosamente", "window move next workspace area de trabalho área silent mover janela próximo próxima silencioso silenciosamente área de trabalho"],
  ["window-move-to-workspace-silent-previous", "Move the window to the previous workspace silently", "Mover a janela para a área de trabalho anterior silenciosamente", "window move previous workspace area de trabalho área silent mover janela anterior silencioso silenciosamente área de trabalho"],
  ["workspace-arrange", "Arrange windows with a temporary layout", "Organizar janelas com um layout temporário", "workspace area de trabalho área arrange layout scrolling dwindle master organize organizar layout janelas"],
  ["workspace-move-down", "Move the workspace down the list", "Mover a área de trabalho para baixo na lista", "workspace area de trabalho área move down list reorder mover área de trabalho baixo lista"],
  ["workspace-move-to-output", "Move a workspace to an output", "Mover uma área de trabalho para um monitor", "workspace area de trabalho área move output monitor destination mover área de trabalho saída saida monitor"],
  ["workspace-move-to-output-down", "Move the workspace to the output below", "Mover a área de trabalho para o monitor abaixo", "workspace area de trabalho área move output down monitor mover área de trabalho saída saida abaixo"],
  ["workspace-move-to-output-left", "Move the workspace to the output on the left", "Mover a área de trabalho para o monitor à esquerda", "workspace area de trabalho área move output left monitor mover área de trabalho saída saida esquerda"],
  ["workspace-move-to-output-next", "Move the workspace to the next output", "Mover a área de trabalho para o próximo monitor", "workspace area de trabalho área move output next monitor mover área de trabalho saída saida próximo proxima"],
  ["workspace-move-to-output-previous", "Move the workspace to the previous output", "Mover a área de trabalho para o monitor anterior", "workspace area de trabalho área move output previous monitor mover área de trabalho saída saida anterior"],
  ["workspace-move-to-output-right", "Move the workspace to the output on the right", "Mover a área de trabalho para o monitor à direita", "workspace area de trabalho área move output right monitor mover área de trabalho saída saida direita"],
  ["workspace-move-to-output-up", "Move the workspace to the output above", "Mover a área de trabalho para o monitor acima", "workspace area de trabalho área move output up monitor mover área de trabalho saída saida acima"],
  ["workspace-move-up", "Move the workspace up the list", "Mover a área de trabalho para cima na lista", "workspace area de trabalho área move up list reorder mover área de trabalho cima lista"],
  ["workspace-next", "Switch to the next workspace", "Ir para a próxima área de trabalho", "workspace area de trabalho área next switch trocar próximo próxima"],
  ["workspace-previous", "Switch to the previous workspace", "Ir para a área de trabalho anterior", "workspace area de trabalho área previous switch anterior"],
  ["workspace-return-home", "Return moved workspaces to their home output", "Devolver áreas de trabalho movidas ao monitor de origem", "workspace areas de trabalho áreas de trabalho return home output restore devolver voltar origem saída saida monitor"],
  ["workspace-set-layout", "Set the workspace layout mode", "Definir o modo de layout da área de trabalho", "workspace area de trabalho área set layout mode scrolling dwindle master stacking toggle definir layout modo"],
  ["workspace-swap", "Swap windows with another workspace", "Trocar as janelas com outra área de trabalho", "workspace area de trabalho área swap exchange windows trocar janelas"],
  ["workspace-swap-active-output-down", "Swap active workspace windows with the output below", "Trocar as janelas da área de trabalho ativa com o monitor abaixo", "workspace area de trabalho área swap active output down exchange trocar janelas saída saida abaixo monitor"],
  ["workspace-swap-active-output-left", "Swap active workspace windows with the output on the left", "Trocar as janelas da área de trabalho ativa com o monitor à esquerda", "workspace area de trabalho área swap active output left exchange trocar janelas saída saida esquerda monitor"],
  ["workspace-swap-active-output-next", "Swap active workspace windows with the next output", "Trocar as janelas da área de trabalho ativa com o próximo monitor", "workspace area de trabalho área swap active output next exchange trocar janelas saída saida próximo proxima monitor"],
  ["workspace-swap-active-output-previous", "Swap active workspace windows with the previous output", "Trocar as janelas da área de trabalho ativa com o monitor anterior", "workspace area de trabalho área swap active output previous exchange trocar janelas saída saida anterior monitor"],
  ["workspace-swap-active-output-right", "Swap active workspace windows with the output on the right", "Trocar as janelas da área de trabalho ativa com o monitor à direita", "workspace area de trabalho área swap active output right exchange trocar janelas saída saida direita monitor"],
  ["workspace-swap-active-output-up", "Swap active workspace windows with the output above", "Trocar as janelas da área de trabalho ativa com o monitor acima", "workspace area de trabalho área swap active output up exchange trocar janelas saída saida acima monitor"],
  ["workspace-switch", "Switch to a workspace", "Mudar para uma área de trabalho", "workspace area de trabalho área switch go select trocar ir mudar"],
  ["workspace-toggle-show-desktop", "Minimize or restore floating windows", "Mostrar a área de trabalho ou restaurar janelas flutuantes", "workspace area de trabalho área toggle show desktop minimize restore windows alternar mostrar minimizar restaurar janelas"],
  // Overview
  ["overview-close", "Close the overview", "Fechar a visão geral", "overview close spread workspace fechar visão geral janelas"],
  ["overview-open", "Open the overview or window spread", "Abrir a visão geral ou o modo de janelas", "overview open spread workspace abrir visão geral janelas"],
  ["overview-toggle", "Open or close the overview", "Abrir ou fechar a visão geral", "overview toggle open close spread workspace alternar abrir fechar visão geral janelas"],
  // System
  ["cheatsheet-close", "Hide the keybind cheatsheet", "Ocultar o guia de atalhos", "cheatsheet close hide shortcuts help keybinds guia atalhos fechar ocultar"],
  ["cheatsheet-open", "Show the keybind cheatsheet", "Mostrar o guia de atalhos", "cheatsheet open show shortcuts help keybinds guia atalhos abrir mostrar"],
  ["cheatsheet-toggle", "Show or hide the keybind cheatsheet", "Mostrar ou ocultar o guia de atalhos", "cheatsheet toggle show hide shortcuts help keybinds alternar guia atalhos"],
  ["config-reload", "Reload the configuration", "Recarregar a configuração", "config reload refresh restart configuration recarregar configuração"],
  ["cursor-hide", "Hide the cursor until pointer activity", "Ocultar o cursor até haver movimento do ponteiro", "cursor hide pointer mouse ocultar cursor ponteiro mouse"],
  ["cursor-show", "Show the cursor and restart its inactivity timeout", "Mostrar o cursor e reiniciar o tempo de inatividade", "cursor show pointer mouse reset timeout mostrar cursor ponteiro mouse"],
  ["dpms-off", "Power off an output", "Desligar um monitor", "dpms off power display monitor screen desligar tela monitor saída saida"],
  ["dpms-on", "Power on an output", "Ligar um monitor", "dpms on power display monitor screen ligar tela monitor saída saida"],
  ["effect-border-cycle", "Cycle the active border effect", "Alternar o efeito de borda ativo", "effect border cycle outline frame alternar efeito borda contorno janela"],
  ["effect-border-reset", "Reset border effects to the configuration", "Restaurar os efeitos de borda da configuração", "effect border reset restore clear restaurar efeito borda"],
  ["effect-border-set", "Select the border effect preset or turn it off", "Selecionar a predefinição de efeito de borda ou desligá-la", "effect border set preset predefinição off select efeito borda definir selecionar desligar"],
  ["effect-border-toggle", "Enable or disable the border effect", "Ativar ou desativar o efeito de borda", "effect border toggle enable disable on off alternar efeito borda ativar desativar"],
  ["effect-cursor-cycle", "Cycle the active cursor effect", "Alternar o efeito de cursor ativo", "effect cursor cycle pointer alternar efeito cursor ponteiro"],
  ["effect-cursor-reset", "Reset cursor effects to the configuration", "Restaurar os efeitos de cursor da configuração", "effect cursor reset restore clear restaurar efeito cursor"],
  ["effect-cursor-set", "Select the cursor effect preset or turn it off", "Selecionar a predefinição de efeito de cursor ou desligá-la", "effect cursor set preset predefinição off select efeito cursor definir selecionar desligar"],
  ["effect-cursor-toggle", "Enable or disable the cursor effect", "Ativar ou desativar o efeito de cursor", "effect cursor toggle enable disable on off alternar efeito cursor ativar desativar"],
  ["effect-screen-cycle", "Cycle the active screen effect", "Alternar o efeito de tela ativo", "effect screen cycle display monitor alternar efeito tela monitor saída"],
  ["effect-screen-reset", "Reset screen effects to the configuration", "Restaurar os efeitos de tela da configuração", "effect screen reset restore clear restaurar efeito tela"],
  ["effect-screen-set", "Select the screen effect preset or turn it off", "Selecionar a predefinição de efeito de tela ou desligá-la", "effect screen set preset predefinição off select efeito tela definir selecionar desligar"],
  ["effect-screen-toggle", "Enable or disable the screen effect", "Ativar ou desativar o efeito de tela", "effect screen toggle enable disable on off alternar efeito tela ativar desativar"],
  ["effect-window-cycle", "Cycle the active window effect", "Alternar o efeito de janela ativo", "effect window cycle frame alternar efeito janela moldura"],
  ["effect-window-reset", "Reset window effects to the configuration", "Restaurar os efeitos de janela da configuração", "effect window reset restore clear restaurar efeito janela"],
  ["effect-window-set", "Select the window effect preset or turn it off", "Selecionar a predefinição de efeito de janela ou desligá-la", "effect window set preset predefinição off select efeito janela definir selecionar desligar"],
  ["effect-window-toggle", "Enable or disable the window effect", "Ativar ou desativar o efeito de janela", "effect window toggle enable disable on off alternar efeito janela ativar desativar"],
  ["keyboard-layout-next", "Switch the keyboard to its next layout", "Trocar o teclado para o próximo layout", "keyboard layout next language input trocar teclado layout próximo idioma"],
  ["output-disable", "Remove an output from the desktop", "Remover um monitor da área de trabalho", "output disable remove monitor display screen desativar remover saída saida monitor tela área de trabalho"],
  ["output-enable", "Add an output to the desktop", "Adicionar um monitor à área de trabalho", "output enable add monitor display screen ativar adicionar saída saida monitor tela área de trabalho"],
  ["output-sdr-white", "Set the SDR white level of an output", "Definir o nível de branco SDR de um monitor", "output sdr white brightness nits reference cd/m2 display monitor definir branco brilho saída saida tela"],
  ["output-toggle", "Enable or disable an output", "Ativar ou desativar um monitor", "output toggle enable disable monitor display screen alternar ativar desativar saída saida monitor tela"],
  ["session-quit", "Quit the session", "Encerrar a sessão", "session quit exit logout shutdown sair encerrar terminar fechar sessão desligar"],
  ["shortcuts-inhibit-toggle", "Toggle shortcut inhibition for the focused surface", "Alternar a inibição de atalhos para a janela em foco", "shortcuts inhibit toggle block disable atalhos inibir alternar bloquear desativar superfície janela"],
  ["submap", "Enter a submap or leave it with reset", "Entrar em um submapa ou sair com reset", "submap layer mode enter leave reset submapa camada modo entrar sair redefinir"],
  ["zoom-in", "Zoom in on the output under the pointer", "Aumentar o zoom do monitor sob o ponteiro", "zoom in magnify increase enlarge screen ampliar aumentar zoom tela monitor ponteiro"],
  ["zoom-out", "Zoom out on the output under the pointer", "Diminuir o zoom do monitor sob o ponteiro", "zoom out reduce shrink screen diminuir reduzir zoom tela monitor ponteiro"],
  ["zoom-reset", "Reset zoom on the output under the pointer", "Restaurar o zoom do monitor sob o ponteiro", "zoom reset restore normal screen redefinir restaurar zoom tela monitor ponteiro"]
];

// Hydra IPC pairs: [target + " " + method, English title, Portuguese title, search keywords (pt/en)].
var HYDRA_DATA = [
  ["launcher toggle", "Open or close the app launcher", "Abrir ou fechar o menu de aplicativos", "launcher menu apps applications open close toggle search lançador menu aplicativos abrir fechar alternar"],
  ["launcher clipboard", "Open or close clipboard history", "Abrir ou fechar o histórico da área de transferência", "launcher clipboard history copy paste área de transferência histórico copiar colar abrir fechar"],
  ["settings toggle", "Open or close Settings", "Abrir ou fechar as Configurações", "settings preferences config open close toggle configurações preferências abrir fechar"],
  ["settings open", "Open Settings", "Abrir as Configurações", "settings preferences config open configurações preferências abrir"],
  ["controlCenter toggle", "Open or close the control center", "Abrir ou fechar a central de controle", "control center quick settings panel toggles open close central controle painel rápido abrir fechar"],
  ["notifications toggleHistory", "Open or close notification history", "Abrir ou fechar o histórico de notificações", "notifications history alert open close notificações histórico alertas abrir fechar"],
  ["notifications toggleDND", "Toggle Do Not Disturb", "Alternar Não perturbe", "notifications dnd do not disturb mute notifications não perturbe silenciar notificações alternar"],
  ["calendar toggle", "Open or close the calendar", "Abrir ou fechar o calendário", "calendar date events agenda abrir fechar calendário"],
  ["bar toggle", "Show or hide the bar", "Mostrar ou ocultar a barra", "bar panel top show hide toggle barra painel mostrar ocultar alternar"],
  ["sessionMenu toggle", "Open or close the session menu", "Abrir ou fechar o menu de sessão", "session menu logout shutdown reboot lock open close sessão menu sair encerrar reiniciar bloquear abrir fechar"],
  ["lockScreen lock", "Lock the screen", "Bloquear a tela", "lock screen session secure bloquear tela sessão"],
  ["screenToolkit annotate", "Capture and annotate the screen", "Capturar e anotar a tela", "screen toolkit annotate capture screenshot print region draw capturar tela captura print anotar"],
  ["screenToolkit annotateWindow", "Capture and annotate a window", "Capturar e anotar uma janela", "screen toolkit annotate window capture screenshot print draw capturar janela captura print anotar"],
  ["screenToolkit annotateFullscreen", "Capture and annotate the full screen", "Capturar e anotar a tela inteira", "screen toolkit annotate fullscreen capture screenshot print tela cheia capturar anotar print"],
  ["screenToolkit colorPicker", "Pick a color from the screen", "Escolher uma cor da tela", "screen color picker eyedropper capture tela cor seletor conta-gotas capturar"],
  ["screenToolkit record", "Record the screen", "Gravar a tela", "screen record video capture recording gravar tela vídeo captura"],
  ["screenToolkit ocr", "Extract text from the screen", "Extrair texto da tela", "screen ocr text capture read recognition tela texto capturar reconhecer extrair"],
  ["volume increase", "Turn the volume up", "Aumentar o volume", "volume audio sound louder up increase som áudio volume aumentar"],
  ["volume decrease", "Turn the volume down", "Diminuir o volume", "volume audio sound quieter lower down decrease som áudio volume diminuir"],
  ["volume muteOutput", "Mute or unmute audio output", "Silenciar ou ativar o som", "volume audio mute unmute sound speaker output silenciar mutar som áudio saída"],
  ["brightness increase", "Increase brightness", "Aumentar o brilho", "brightness screen display light up increase brilho tela monitor aumentar claridade"],
  ["brightness decrease", "Decrease brightness", "Diminuir o brilho", "brightness screen display dim down decrease brilho tela monitor diminuir"],
  ["media playPause", "Play or pause media", "Reproduzir ou pausar mídia", "media play pause music video player reproduzir pausar música vídeo mídia"],
  ["media next", "Next track", "Próxima faixa", "media next track song skip music próxima faixa música avançar vídeo"],
  ["media previous", "Previous track", "Faixa anterior", "media previous track song back music faixa anterior música voltar vídeo"],
  ["windowSwitcher open", "Open the window switcher", "Abrir o alternador de janelas", "window switcher open overview alt tab tarefas alternador janelas abrir"],
  ["windowSwitcher hold", "Hold the window switcher open", "Manter o alternador de janelas aberto", "window switcher hold next cycle alt tab alternador janelas manter aberto"],
  ["windowSwitcher holdPrevious", "Hold the window switcher open backwards", "Manter o alternador de janelas aberto para trás", "window switcher hold previous backwards cycle alternador janelas anterior voltar manter"],
  ["windowSwitcher close", "Close the window switcher", "Fechar o alternador de janelas", "window switcher close cancel dismiss alternador janelas fechar cancelar"],
  ["windowSwitcher next", "Select the next window in the switcher", "Selecionar a próxima janela no alternador", "window switcher next cycle forward select alternador janelas próxima avançar selecionar"],
  ["windowSwitcher previous", "Select the previous window in the switcher", "Selecionar a janela anterior no alternador", "window switcher previous back cycle select alternador janelas anterior voltar selecionar"]
];

var CATEGORIES = [
  ["Todas", "All"],
  ["Personalizados", "Custom"],
  ["Aplicativos", "Applications"],
  ["Janelas", "Windows"],
  ["Foco", "Focus"],
  ["Mídia", "Media"],
  ["Captura", "Capture"],
  ["Sistema", "System"],
  ["Áreas de trabalho", "Workspaces"],
  ["Área de trabalho", "Workspace"],
  ["Navegação", "Navigation"],
  ["Sessão", "Session"],
  ["Lançador", "Launcher"],
  ["Barra", "Bar"],
  ["Configurações", "Settings"],
  ["Hydra", "Hydra"],
  ["Umbriel", "Umbriel"],
  ["Janelas de apoio (scratchpad)", "Scratchpads"],
  ["Visão geral", "Overview"],
  ["Mover e redimensionar", "Move & size"],
  ["Compartilhamento de tela", "Screencasting"],
  ["Geral", "General"],
  ["Aparência", "Appearance"],
  ["Entrada", "Input"],
  ["Monitores", "Output"],
  ["Layout", "Layout"],
  ["Efeitos", "Effects"],
  ["Animações", "Animations"],
  ["Acesso", "Access"],
  ["Diagnóstico", "Diagnostics"]
];

var DEFAULT_LABELS = [
  ["Lançador", "Launcher"],
  ["Alternador de janelas", "Window switcher"],
  ["Alternador: anterior", "Switcher: previous"],
  ["Área de transferência", "Clipboard"],
  ["Configurações", "Settings"],
  ["Central de controle", "Control center"],
  ["Notificações", "Notifications"],
  ["Calendário", "Calendar"],
  ["Barra", "Bar"],
  ["Menu de sessão", "Session menu"],
  ["Bloquear", "Lock"],
  ["Terminal", "Terminal"],
  ["Arquivos", "Files"],
  ["Fechar janela", "Close window"],
  ["Flutuante", "Floating"],
  ["Tela cheia", "Fullscreen"],
  ["Maximizar coluna", "Maximize column"],
  ["Fixar janela", "Pin window"],
  ["Ciclar largura", "Cycle width"],
  ["Ciclar largura para trás", "Cycle width backwards"],
  ["Visão geral", "Overview"],
  ["Alternar layout", "Toggle layout"],
  ["Mostrar janelas de apoio", "Show scratchpad"],
  ["Mover para janelas de apoio", "Move to scratchpad"],
  ["Próxima janela de apoio", "Next in scratchpad"],
  ["Atalhos inibidos: alternar", "Inhibit shortcuts: toggle"],
  ["Próxima área de trabalho", "Next workspace"],
  ["Área de trabalho anterior", "Previous workspace"],
  ["Aumentar volume", "Volume up"],
  ["Diminuir volume", "Volume down"],
  ["Silenciar", "Mute"],
  ["Aumentar brilho", "Bright up"],
  ["Diminuir brilho", "Bright down"],
  ["Reproduzir", "Play"],
  ["Pausar", "Pause"],
  ["Próxima", "Next"],
  ["Anterior", "Previous"]
];

var FOCUS_LABELS = {
  left: ["Foco à esquerda", "Focus left"],
  right: ["Foco à direita", "Focus right"],
  up: ["Foco acima", "Focus up"],
  down: ["Foco abaixo", "Focus down"]
};

var MOVE_LABELS = {
  left: ["Mover para a esquerda", "Move left"],
  right: ["Mover para a direita", "Move right"],
  up: ["Mover para cima", "Move up"],
  down: ["Mover para baixo", "Move down"]
};

var CATEGORY_ALIASES = {
  "workspaces": "Áreas de trabalho",
  "workspace": "Área de trabalho",
  "scratchpads": "Janelas de apoio (scratchpad)",
  "scratchpad": "Janelas de apoio (scratchpad)",
  "screencast": "Compartilhamento de tela",
  "saída": "Monitores",
  "saida": "Monitores"
};

var DEFAULT_ALIASES = {
  "mostrar scratchpad": "Mostrar janelas de apoio",
  "mover ao scratchpad": "Mover para janelas de apoio",
  "próximo no scratchpad": "Próxima janela de apoio",
  "proximo no scratchpad": "Próxima janela de apoio",
  "próximo workspace": "Próxima área de trabalho",
  "proximo workspace": "Próxima área de trabalho",
  "workspace anterior": "Área de trabalho anterior"
};

var UMBRIEL = {};
var HYDRA = {};
var CATEGORY_INDEX = {};
var DEFAULT_INDEX = {};

(function init() {
  var i;
  for (i = 0; i < UMBRIEL_DATA.length; ++i) {
    var u = UMBRIEL_DATA[i];
    UMBRIEL[u[0]] = { en: u[1], pt: u[2], kw: u[3] || "" };
  }
  for (i = 0; i < HYDRA_DATA.length; ++i) {
    var h = HYDRA_DATA[i];
    HYDRA[h[0]] = { en: h[1], pt: h[2], kw: h[3] || "" };
  }
  for (i = 0; i < CATEGORIES.length; ++i) {
    var c = CATEGORIES[i];
    CATEGORY_INDEX[c[0].toLowerCase()] = i;
    CATEGORY_INDEX[c[1].toLowerCase()] = i;
  }
  for (i = 0; i < DEFAULT_LABELS.length; ++i) {
    var d = DEFAULT_LABELS[i];
    DEFAULT_INDEX[d[0].toLowerCase()] = i;
    DEFAULT_INDEX[d[1].toLowerCase()] = i;
  }
  for (var categoryKey in CATEGORY_ALIASES) {
    var categoryTarget = CATEGORY_ALIASES[categoryKey].toLowerCase();
    if (Object.prototype.hasOwnProperty.call(CATEGORY_INDEX, categoryTarget))
      CATEGORY_INDEX[categoryKey.toLowerCase()] = CATEGORY_INDEX[categoryTarget];
  }
  for (var defaultKey in DEFAULT_ALIASES) {
    var defaultTarget = DEFAULT_ALIASES[defaultKey].toLowerCase();
    if (Object.prototype.hasOwnProperty.call(DEFAULT_INDEX, defaultTarget))
      DEFAULT_INDEX[defaultKey.toLowerCase()] = DEFAULT_INDEX[defaultTarget];
  }
})();

function actionKey(kind, action) {
  var text = action === undefined || action === null ? "" : String(action).trim();
  if (text === "")
    return "";
  var parts = text.split(/\s+/);
  if (kind === "umbriel")
    return parts[0] || "";
  if (kind === "hydra")
    return parts.length >= 2 ? parts[0] + " " + parts[1] : (parts[0] || "");
  return "";
}

function actionEntry(kind, action) {
  var k = String(kind || "").toLowerCase();
  var key = actionKey(k, action);
  if (key === "")
    return null;
  if (k === "umbriel")
    return UMBRIEL[key] || null;
  if (k === "hydra")
    return HYDRA[key] || null;
  return null;
}

function actionName(pt, kind, action, fallback) {
  var entry = actionEntry(kind, action);
  if (entry)
    return pt ? entry.pt : entry.en;
  if (fallback !== undefined && fallback !== null && String(fallback) !== "")
    return String(fallback);
  var key = actionKey(String(kind || "").toLowerCase(), action);
  if (key !== "")
    return key;
  return action === undefined || action === null ? "" : String(action);
}

function keywords(kind, action) {
  var entry = actionEntry(kind, action);
  return entry ? entry.kw : "";
}

function category(text, pt) {
  var value = text === undefined || text === null ? "" : String(text);
  if (value === "")
    return value;
  var index = CATEGORY_INDEX[value.toLowerCase()];
  if (index === undefined)
    return value;
  var pair = CATEGORIES[index];
  return pt ? pair[0] : pair[1];
}

function chord(value, mod) {
  var text = value === undefined || value === null ? "" : String(value).trim();
  if (text === "")
    return "";
  var physical = mod === undefined || mod === null ? "" : String(mod).trim();
  if (physical === "")
    physical = "Super";
  var parts = text.split("+");
  var out = [];
  for (var i = 0; i < parts.length; ++i) {
    var part = parts[i].trim();
    if (part === "")
      continue;
    var lower = part.toLowerCase();
    if (lower === "mod" || lower === "super" || lower === "meta" || lower === "logo" || lower === "win" || lower === "cmd") {
      out.push(physical);
    } else if (lower === "control" || lower === "ctrl") {
      out.push("Ctrl");
    } else if (lower === "alt") {
      out.push("Alt");
    } else if (lower === "shift") {
      out.push("Shift");
    } else {
      out.push(part);
    }
  }
  return out.join("+");
}

function translateDefaultLabel(label, pt) {
  var text = String(label || "").trim();
  if (text === "")
    return null;
  var lower = text.toLowerCase();
  if (Object.prototype.hasOwnProperty.call(DEFAULT_INDEX, lower)) {
    var pair = DEFAULT_LABELS[DEFAULT_INDEX[lower]];
    return pt ? pair[0] : pair[1];
  }
  var match = /^foco (left|right|up|down)$/i.exec(text);
  if (match) {
    var focus = FOCUS_LABELS[match[1].toLowerCase()];
    return pt ? focus[0] : focus[1];
  }
  match = /^mover (left|right|up|down)$/i.exec(text);
  if (match) {
    var move = MOVE_LABELS[match[1].toLowerCase()];
    return pt ? move[0] : move[1];
  }
  match = /^(?:workspace|área de trabalho|area de trabalho) (\d+)$/i.exec(text);
  if (match)
    return pt ? ("Área de trabalho " + match[1]) : ("Workspace " + match[1]);
  match = /^(?:mover janela para|move window to) (\d+)$/i.exec(text);
  if (match)
    return pt ? ("Mover janela para " + match[1]) : ("Move window to " + match[1]);
  return null;
}

function isTechnicalLabel(kind, action, label, id) {
  var a = String(action || "").trim();
  var text = String(label || "").trim();
  if (text === "")
    return false;
  if (a !== "" && text.toLowerCase() === a.toLowerCase())
    return true;
  if (id !== "" && text === id)
    return true;
  var lower = text.toLowerCase();
  if (kind === "umbriel" && a !== "") {
    var key = a.split(/\s+/)[0];
    if (key !== "" && lower === key.toLowerCase())
      return true;
  }
  if (kind === "hydra" && a !== "") {
    var parts = a.split(/\s+/);
    if (parts.length >= 2 && lower === (parts[0] + " " + parts[1]).toLowerCase())
      return true;
  }
  if (a.length > 60 && text === a.slice(0, 57) + "...")
    return true;
  return false;
}

function matchesAlternateTitle(kind, action, label) {
  var entry = actionEntry(kind, action);
  if (!entry)
    return false;
  var lower = String(label || "").trim().toLowerCase();
  return lower === entry.en.toLowerCase() || lower === entry.pt.toLowerCase();
}

function rowName(row, pt) {
  if (!row || typeof row !== "object")
    return "";
  var label = row.label === undefined || row.label === null ? "" : String(row.label).trim();
  var kind = row.type === undefined || row.type === null ? "" : String(row.type);
  var action = row.action === undefined || row.action === null ? "" : String(row.action).trim();
  var id = row.id === undefined || row.id === null ? "" : String(row.id);
  var title = actionEntry(kind, action) ? actionName(pt, kind, action, "") : "";
  if (label === "")
    return title !== "" ? title : (action !== "" ? action : id);
  if (isTechnicalLabel(kind, action, label, id) || matchesAlternateTitle(kind, action, label))
    return title !== "" ? title : (translateDefaultLabel(label, pt) || label);
  if (row.custom === true)
    return label;
  var mapped = translateDefaultLabel(label, pt);
  return mapped !== null ? mapped : label;
}
