# mouse-bun-zig-test

Exemplo simples de listener de mouse no Windows usando:

- Zig (DLL nativa)
- Bun (`bun:ffi`)

## Requisitos

- Windows
- Zig 0.15+
- Bun

## Passos simples

1. Compile a DLL nativa:

```powershell
cd native
zig build
```

2. Volte para a raiz e rode o app Bun:

```powershell
cd ..
bun run src/main.ts
```

3. Mova o mouse e veja os eventos no terminal.

4. Para parar, use `Ctrl + C`.

## Estrutura

- `native/src/mouse_listener.zig`: listener nativo + fila de eventos
- `native/build.zig`: build da DLL
- `src/main.ts`: cliente Bun que lê os eventos
