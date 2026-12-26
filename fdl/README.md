# Arquivos FDL por plataforma Unisoc / Realme

O repositório já inclui os arquivos FDL padrão para **UMS9230** (testados no **Realme Note 50 / RMX3834**) na raiz do projeto:
- `fdl1-dl.bin` / `fdl1-sign.bin`
- `fdl2-dl.bin` / `fdl2-sign.bin`

Para outros chips Unisoc da linha Realme, extraia os arquivos `fdl1` e `fdl2` do firmware oficial (`.pac`) do **mesmo modelo** e coloque nas pastas abaixo:

- `fdl/ums9230/` — T606 / T612 / T616 (C30, C31, C33, C35, C51, C53, C61, C63, Note 50, Note 60, Narzo 50A Prime, N53, etc.)
- `fdl/sc9863a/` — SC9863A / SC9863A1 (C11 2021, C21Y, C25Y, Narzo 50i)
- `fdl/ums512/` — T610 / T618
- `fdl/ums9620/` — UMS9620 / UMS9621 (T760 / T820)
- `fdl/custom/` — Qualquer outro modelo Realme Unisoc

> **Atenção:** Nunca grave partições usando FDL incompatível. Sempre execute primeiro a opção **1 - Listar partições** para validar a comunicação.
