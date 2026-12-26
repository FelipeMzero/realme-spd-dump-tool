# Realme SPD Dump Tool (pt-BR)

Utilitário em **português (pt-BR)** baseado no `spd_dump.exe` para manutenção, leitura (dump), gravação e limpeza de aparelhos **Realme com plataforma Unisoc / Spreadtrum**.

## Como usar

1. Dê um duplo clique em **`iniciar.bat`** (ou execute `realme_tool.ps1` no PowerShell).
2. Feche programas que disputam a porta COM (UnlockTool, Android Multi Tool, etc.).
3. Desligue o aparelho, segure **VOL -** (ou **VOL +** em alguns modelos) e conecte o cabo USB em uma porta **USB 2.0 traseira**.

## Menu principal

| Opção | Descrição |
| :---: | :--- |
| **1** | **Listar partições** — exibe a tabela na tela, salva XML em `output\` ou consulta `partition_*.xml` local |
| **2** | **Dump de arquivos** — salva partição específica, dump completo (`r all`), leve (`r all_lite`), backup de segurança ou `read_part` na pasta **`output\`** |
| **3** | **Gravação de arquivos** — lê arquivos novos da pasta **`input\`** (individual, em lote ou `miscdata.bin` + erase userdata com verificação de tamanho) |
| **4** | **Erase userdata** — apaga apenas `userdata`, wipe completo (`userdata` + `cache` + `metadata`) ou partição específica (com confirmação) |
| **5** | **Selecionar modelo / perfil Realme** — alterna entre perfis UMS9230, SC9863A, UMS512, UMS9620/9621 ou perfil personalizado |
| **6** | **Configurações de conexão** — `--wait`, `--verbose`, `exec_addr`, FDL assinado, `--kick/--kickto`, `blk_size`, comando final e logs |
| **7** | **Ajuda e dicas** — orientações de drivers e conexão |

## Estrutura de pastas

```text
spd_dump_rmx3834/
├── iniciar.bat              # Atalho para abrir o menu interativo
├── realme_tool.ps1          # Script principal com menus em pt-BR
├── perfis_realme.json       # Perfis de compatibilidade Realme Unisoc
├── spd_dump.exe             # Executável spd_dump (Spreadtrum/Unisoc)
├── fdl/                     # Pasta para FDLs adicionais de outros modelos
├── output/                  # Destino automático de todos os dumps e XMLs
├── input/                   # Origem dos novos arquivos (.bin/.img) para gravação
└── docs/                    # Página web / GitHub Pages (fonte Outfit)
```

## Compatibilidade Realme (Unisoc)

- **UMS9230 (T606 / T612 / T616):** Note 50 (`RMX3834`), Note 60 (`RMX3933`), Note 60x (`RMX3938`), C30, C30s, C31, C33, C35, C51, C53, C61, C63, C71, Narzo 50A Prime, 50i Prime, N53, N61, N63.
- **SC9863A / SC9863A1:** C11 2021 (`RMX3231`), C21Y (`RMX3261`/`RMX3263`), C25Y (`RMX3265`/`RMX3269`), Narzo 50i (`RMX3235`) — requer FDLs do modelo em `fdl/sc9863a/`.
- **UMS512 (T610 / T618):** variantes compatíveis — requer FDLs em `fdl/ums512/`.
- **UMS9620 / UMS9621 (T760 / T820):** modelos Realme 5G Unisoc — requer FDLs em `fdl/ums9620/`.
- **Perfil personalizado:** permite informar qualquer par `fdl1`/`fdl2` e endereços hexadecimais.

> **Aviso:** Modelos Realme baseados em **MediaTek** ou **Qualcomm** não utilizam `spd_dump`.

## Segurança

- Dumps pessoais (`data/`, `Log/`, conteúdo de `output/` e `input/`) estão ignorados pelo `.gitignore`.
- Sempre faça backup de `miscdata`, `prodnv` e `persist` antes de gravar qualquer partição.
- Gravar arquivos incompatíveis pode causar brick no aparelho. Use por sua conta e risco.
