# Diretrizes do Projeto

## Diretório de Trabalho
- O diretório raiz deste projeto é `/home/korwoo/projetos/demo`.
- Sempre que criar, ler ou editar arquivos, use caminhos absolutos baseados neste diretório.
- O argumento `filePath` das ferramentas MCP deve ser sempre um caminho absoluto.

## Ferramentas
- Use a ferramenta MCP de filesystem para criar e editar arquivos.
- Se precisar testar algo no terminal, peça permissão antes.

## Memória
- No início de cada sessão, leia `/home/korwoo/projetos/demo/MEMORIA-PROJETO.md` e `/home/korwoo/projetos/demo/memoria/README.md`.
- Ao concluir tarefa relevante, registre 1–3 linhas com data no `MEMORIA-PROJETO.md`.
- Use o comando `/memoria` para consultar, adicionar ou consolidar.
- Nunca grave segredos, tokens ou chaves nesses arquivos.

## Arquitetura Visual (Godot 4.x)
- **Declarável no Editor × Runtime Obrigatório**: **Declarável no Editor** é tudo que o Godot consegue representar/configurar no editor (`.tscn`, Inspector, sinais visuais, recursos, animações, composição) — deve ficar no editor. **Runtime Obrigatório** é só o que o editor não comporta de forma alguma (spawn/pool dinâmico, lógica por frame, procedural em runtime, integração assíncrona/rede) — pode ficar em código. Na dúvida, trate como Declarável no Editor.
- **Editor Visual Primeiro**: proibido `Node.new()`/`add_child()` para hierarquias estáticas; use cenas `.tscn` montadas no Scene Dock e `@export var ...: PackedScene` para spawns dinâmicos.
- **Zero edição manual de `.tscn`/`.tres`**: nunca edite `.tscn`/`.tres` em texto bruto. Sem ponte MCP ativa do editor Godot, entregue apenas `.gd` + checklist para o editor; com MCP Godot ativo, use apenas as ferramentas da ponte.
- **Inspector e sinais visuais**: exponha parâmetros/referências com `@export` tipado (sem fixar no `_ready()`); não use `.connect()` para nós estáticos da mesma cena — declare `signal` e conecte em *Node -> Signals*.
- **Sistemas nativos**: prefira `AnimationPlayer`/`AnimationTree` a `Tween`, `TileMapLayer`/`GridMap` a matrizes em código e `Resource` (`.tres`) para dados reutilizáveis. Scripts devem ser mínimos.
- **Composição e Call Down, Signal Up**: prefira componentes `class_name`; pai acessa filhos via `@export` ou `%NomeUnico` (mesma `.tscn`; proibido `$Caminho/Longo`); filho nunca usa `get_parent()`, apenas emite `signal` no passado. Toda `.tscn` deve rodar isolada com `F6`.
- **Organização, GDScript e `.uid`**: agrupe novos módulos por funcionalidade (`snake_case` em pastas/ficheiros/vars/funções/sinais/grupos; `PascalCase` em nós/`class_name`; `UPPER_CASE` em consts/enums); siga a ordem GDScript (`@tool`/`@icon` → `class_name`/`extends` → `##` → `signal` → `enum`/`const` → `@export` → vars → `@onready` → `_init`/`_ready`/métodos); nunca apague nem ignore `.uid` (mova junto com `.gd`/`.gdshader`).
- **Contrato de Paragem**: quando a tarefa exigir criar `.tscn`, adicionar nós, marcar `%`, ligar sinais ou configurar `TileMapLayer`/`AnimationPlayer`/`.tres` (sem MCP Godot ativo), implemente apenas os `.gd` necessários, **pare** e entregue uma checklist sequencial para o editor. Use a skill global `godot-visual-first` para o fluxo completo.
