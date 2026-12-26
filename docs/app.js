const menuDetails = {
  "1": {
    title: "1 — Listar partições",
    desc: "Executa `p` para listar as partições direto do aparelho, salva `output/partition_list_DATA.xml` ou consulta o XML local.",
    cmd: "spd_dump.exe --wait 180 exec_addr 0x65015f08 fdl fdl1-dl.bin 0x65000800 fdl fdl2-dl.bin 0x9efffe00 exec p reset"
  },
  "2": {
    title: "2 — Dump de arquivos -> output\\",
    desc: "Permite dump individual, completo (r all), leve (r all_lite), backup de segurança (miscdata, prodnv, persist, boot, vbmeta) ou read_part.",
    cmd: "spd_dump.exe ... exec path output\\backup_seguranca r miscdata r prodnv r boot_a reset"
  },
  "3": {
    title: "3 — Gravação de arquivos <- input\\",
    desc: "Lista os arquivos .bin/.img da pasta input\\, sugere o nome da partição, valida tamanho (ex: miscdata 1 MB) e exige digitar SIM.",
    cmd: "spd_dump.exe ... exec w miscdata input\\miscdata.bin reset"
  },
  "4": {
    title: "4 — Erase userdata",
    desc: "Apaga apenas userdata, faz wipe completo (userdata + cache + metadata) ou apaga partição específica após digitar APAGAR.",
    cmd: "spd_dump.exe ... exec e userdata reset"
  }
};

const profiles = [
  {
    nome: "Realme Note 50 (RMX3834)",
    soc: "UMS9230",
    socLabel: "UMS9230 (T612)",
    modelos: "RMX3834",
    addrs: "0x65000800 / 0x9efffe00 / 0x65015f08",
    status: "Pronto (FDL incluído)",
    statusClass: "status-ok"
  },
  {
    nome: "Realme UMS9230 (Linha C / Note / Narzo)",
    soc: "UMS9230",
    socLabel: "UMS9230 (T606 / T612 / T616)",
    modelos: "Note 60 (RMX3933), Note 60x (RMX3938), C30 (RMX3581), C30s (RMX3690), C31 (RMX3501), C33 (RMX3624/RMX3627), C35 (RMX3511), C51 (RMX3830), C53 (RMX3760/RMX3762), C61 (RMX3930), C63 (RMX3939), C71 (RMX5303), Narzo 50A Prime, 50i Prime, N53, N61, N63",
    addrs: "0x65000800 / 0x9efffe00 / 0x65015f08",
    status: "Fallback raiz / fdl/ums9230",
    statusClass: "status-ok"
  },
  {
    nome: "Realme SC9863A / SC9863A1",
    soc: "SC9863A",
    socLabel: "SC9863A / SC9863A1",
    modelos: "C11 2021 (RMX3231), C21Y (RMX3261/RMX3263), C25Y (RMX3265/RMX3269), Narzo 50i (RMX3235)",
    addrs: "0x5000 / 0x9efffe00 / 0x4ee8",
    status: "Requer FDL em fdl/sc9863a",
    statusClass: "status-fdl"
  },
  {
    nome: "Realme UMS512",
    soc: "UMS512",
    socLabel: "UMS512 (T610 / T618)",
    modelos: "C21Y / C25Y (variantes T610) e modelos Realme Unisoc T610/T618",
    addrs: "0x5500 / 0x9efffe00 / 0x4ee8",
    status: "Requer FDL em fdl/ums512",
    statusClass: "status-fdl"
  },
  {
    nome: "Realme UMS9620 / UMS9621",
    soc: "UMS9620",
    socLabel: "UMS9620 / UMS9621 (T760 / T820)",
    modelos: "Modelos Realme 5G com plataforma Unisoc UMS9620/UMS9621",
    addrs: "0x65000800 / 0x9efffe00 / 0x65012f08",
    status: "Requer FDL em fdl/ums9620",
    statusClass: "status-fdl"
  }
];

function renderTerminal(op) {
  const item = menuDetails[op];
  const out = document.getElementById("termOutput");
  if (!item || !out) return;
  out.innerHTML = "";
  const title = document.createElement("strong");
  title.textContent = item.title;
  const desc = document.createElement("div");
  desc.textContent = item.desc;
  desc.style.marginBottom = "0.45rem";
  const cmd = document.createElement("code");
  cmd.textContent = item.cmd;
  cmd.style.display = "block";
  cmd.style.wordBreak = "break-all";
  out.appendChild(title);
  out.appendChild(desc);
  out.appendChild(cmd);
}

function renderTable() {
  const body = document.getElementById("compatBody");
  const query = (document.getElementById("searchInput").value || "").toLowerCase().trim();
  const soc = document.getElementById("socFilter").value;
  body.innerHTML = "";

  const filtered = profiles.filter((p) => {
    const matchSoc = soc === "todos" || p.soc === soc;
    const hay = `${p.nome} ${p.socLabel} ${p.modelos} ${p.addrs}`.toLowerCase();
    return matchSoc && (!query || hay.includes(query));
  });

  if (filtered.length === 0) {
    const tr = document.createElement("tr");
    const td = document.createElement("td");
    td.colSpan = 5;
    td.textContent = "Nenhum perfil encontrado para esse filtro. Use o perfil personalizado no menu 5 do script.";
    td.style.color = "#9aa7bd";
    tr.appendChild(td);
    body.appendChild(tr);
    return;
  }

  filtered.forEach((p) => {
    const tr = document.createElement("tr");
    tr.innerHTML = `
      <td><strong>${p.nome}</strong></td>
      <td>${p.socLabel}</td>
      <td>${p.modelos}</td>
      <td><code>${p.addrs}</code></td>
      <td><span class="status-pill ${p.statusClass}">${p.status}</span></td>
    `;
    body.appendChild(tr);
  });
}

document.querySelectorAll(".term-item").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".term-item").forEach((b) => b.classList.remove("active"));
    btn.classList.add("active");
    renderTerminal(btn.dataset.op);
  });
});

document.getElementById("searchInput").addEventListener("input", renderTable);
document.getElementById("socFilter").addEventListener("change", renderTable);

renderTerminal("1");
renderTable();
