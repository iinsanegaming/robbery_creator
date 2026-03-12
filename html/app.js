/* global fetch */

const state = {
  open: false,
  resourceName: null,
  robberies: [],
  types: {},
  selected: null,
  deleteArmedUntil: 0,
  createPickedCoords: null,
  editPickedCoords: null,
};

const $ = (id) => document.getElementById(id);
const app = $("app");
const drawer = $("drawer");
const toast = $("toast");

function setHidden(el, hidden) {
  if (!el) return;
  el.classList.toggle("hidden", hidden);
  el.setAttribute("aria-hidden", hidden ? "true" : "false");
}

function toastMsg(title, desc, kind = "ok") {
  toast.className = `toast ${kind}`;
  toast.innerHTML = `<div class="toastTitle">${escapeHtml(title)}</div><div class="toastDesc">${escapeHtml(
    desc ?? ""
  )}</div>`;
  setHidden(toast, false);
  setTimeout(() => setHidden(toast, true), 2400);
}

function escapeHtml(str) {
  return String(str ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#039;");
}

function postNui(name, data) {
  const res = state.resourceName || "robbery_creator";
  return fetch(`https://${res}/${name}`, {
    method: "POST",
    headers: { "Content-Type": "application/json; charset=UTF-8" },
    body: JSON.stringify(data || {}),
  }).then((r) => r.json().catch(() => ({})));
}

function setTab(tab) {
  document.querySelectorAll(".navItem").forEach((b) => {
    b.classList.toggle("active", b.dataset.tab === tab);
  });
  document.querySelectorAll("[data-panel]").forEach((p) => {
    setHidden(p, p.dataset.panel !== tab);
  });
}

function formatRowSub(r) {
  const type = state.types[r.robberyType]?.label || r.robberyType;
  const min = Number(r.rewardData?.minReward ?? 0);
  const max = Number(r.rewardData?.maxReward ?? 0);
  const dur = Number(r.settings?.duration ?? 0);
  const cd = Number(r.settings?.cooldown ?? 0);
  const law = Number(r.settings?.requiredLaw ?? 0);
  const item = (r.settings?.requiredItem ?? "").trim();

  const bits = [
    `Type=${type}`,
    `Reward=$${min}-$${max}`,
    `Dur=${dur}s`,
    `CD=${cd}s`,
    `Law=${law}`,
  ];
  if (item) bits.push(`Item=${item}`);
  if (r.pedData) bits.push("NPC=Yes");
  if (r.blipData) bits.push("Blip=Yes");
  return bits.join("  |  ");
}

function renderTypes() {
  const cType = $("c_type");
  const eType = $("e_type");
  cType.innerHTML = "";
  eType.innerHTML = "";

  const entries = Object.entries(state.types || {});
  entries.sort((a, b) => (a[1]?.label || a[0]).localeCompare(b[1]?.label || b[0]));
  for (const [key, v] of entries) {
    const label = v?.label || key;
    const o1 = document.createElement("option");
    o1.value = key;
    o1.textContent = label;
    cType.appendChild(o1);
    const o2 = document.createElement("option");
    o2.value = key;
    o2.textContent = label;
    eType.appendChild(o2);
  }
}

function renderList() {
  const list = $("list");
  const empty = $("empty");
  const q = ($("m_search").value || "").toLowerCase().trim();
  list.innerHTML = "";

  const rows = (state.robberies || []).slice().sort((a, b) => Number(a.id) - Number(b.id));
  const filtered = q
    ? rows.filter((r) => {
        const t = state.types[r.robberyType]?.label || r.robberyType || "";
        return String(r.label || "").toLowerCase().includes(q) || String(t).toLowerCase().includes(q);
      })
    : rows;

  setHidden(empty, filtered.length !== 0);
  for (const r of filtered) {
    const typeLabel = state.types[r.robberyType]?.label || r.robberyType || "Unknown";
    const el = document.createElement("div");
    el.className = "row";
    el.innerHTML = `
      <div class="rowMain">
        <div class="rowTitle">#${escapeHtml(r.id)} — ${escapeHtml(r.label || "Untitled")}</div>
        <div class="rowSub">${escapeHtml(formatRowSub(r))}</div>
      </div>
      <div class="pill">${escapeHtml(typeLabel)}</div>
    `;
    el.addEventListener("click", () => openEditor(r.id));
    list.appendChild(el);
  }
}

function openEditor(id) {
  const r = (state.robberies || []).find((x) => Number(x.id) === Number(id));
  if (!r) return;
  state.selected = r;

  $("e_title").textContent = `Edit #${r.id}`;
  $("e_sub").textContent = r.label || "";

  $("e_label").value = r.label || "";
  $("e_type").value = r.robberyType || "";
  $("e_min").value = Number(r.rewardData?.minReward ?? 1);
  $("e_max").value = Number(r.rewardData?.maxReward ?? 1);
  $("e_duration").value = Number(r.settings?.duration ?? 30);
  $("e_cooldown").value = Number(r.settings?.cooldown ?? 900);
  $("e_law").value = Number(r.settings?.requiredLaw ?? 0);
  $("e_item").value = String(r.settings?.requiredItem ?? "");
  $("e_move").checked = false;
  state.editPickedCoords = null;
  $("e_loc").textContent = "Location: Keep existing";

  setHidden(drawer, false);
}

function closeEditor() {
  state.selected = null;
  setHidden(drawer, true);
}

function payloadFromCreate() {
  const label = $("c_label").value.trim();
  const robberyType = $("c_type").value;
  const requiredItem = $("c_item").value.trim();

  return {
    label,
    robberyType,
    coords: state.createPickedCoords,
    rewardData: {
      minReward: Number($("c_min").value || 1),
      maxReward: Number($("c_max").value || 1),
    },
    settings: {
      duration: Number($("c_duration").value || 30),
      cooldown: Number($("c_cooldown").value || 900),
      requiredLaw: Number($("c_law").value || 0),
      requiredItem: requiredItem ? requiredItem : null,
    },
  };
}

function payloadFromEdit() {
  const requiredItem = $("e_item").value.trim();
  return {
    id: Number(state.selected?.id),
    label: $("e_label").value.trim(),
    robberyType: $("e_type").value,
    coords: state.editPickedCoords,
    rewardData: {
      minReward: Number($("e_min").value || 1),
      maxReward: Number($("e_max").value || 1),
    },
    settings: {
      duration: Number($("e_duration").value || 30),
      cooldown: Number($("e_cooldown").value || 900),
      requiredLaw: Number($("e_law").value || 0),
      requiredItem: requiredItem ? requiredItem : null,
    },
    moveToMe: $("e_move").checked,
  };
}

function clearCreate() {
  $("c_label").value = "";
  $("c_item").value = "";
  $("c_min").value = 25;
  $("c_max").value = 75;
  $("c_duration").value = 30;
  $("c_cooldown").value = 900;
  $("c_law").value = 1;
  state.createPickedCoords = null;
  $("c_loc").textContent = "Location: Player position";
}

function openUi(data) {
  state.open = true;
  state.resourceName = data?.resourceName || state.resourceName;
  state.robberies = Array.isArray(data?.robberies) ? data.robberies : [];
  state.types = data?.types || {};
  renderTypes();
  renderList();
  closeEditor();
  setTab("create");
  setHidden(app, false);
  document.body.style.pointerEvents = "auto";
}

function closeUi() {
  state.open = false;
  closeEditor();
  setHidden(app, true);
  document.body.style.pointerEvents = "none";
}

window.addEventListener("message", (event) => {
  const msg = event.data || {};
  if (msg.action === "open") {
    openUi(msg.data || {});
  } else if (msg.action === "close") {
    closeUi();
  } else if (msg.action === "setData") {
    state.robberies = Array.isArray(msg.data?.robberies) ? msg.data.robberies : state.robberies;
    state.types = msg.data?.types || state.types;
    renderTypes();
    renderList();
  } else if (msg.action === "pickedLocation") {
    const target = msg.data?.target;
    const c = msg.data?.coords;
    if (!c || typeof c.x !== "number") return;
    const text = `Location: (${c.x.toFixed(2)}, ${c.y.toFixed(2)}, ${c.z.toFixed(2)})`;
    if (target === "create") {
      state.createPickedCoords = c;
      $("c_loc").textContent = text;
      toastMsg("Picked", "Location set for Create.", "ok");
    } else if (target === "edit") {
      state.editPickedCoords = c;
      $("e_loc").textContent = text;
      toastMsg("Picked", "Location set for Edit.", "ok");
    }
  }
});

document.addEventListener("keydown", (e) => {
  if (!state.open) return;
  if (e.key === "Escape") {
    postNui("close", {});
    e.preventDefault();
  }
});

document.querySelectorAll(".navItem").forEach((b) => {
  b.addEventListener("click", () => setTab(b.dataset.tab));
});

$("btnClose").addEventListener("click", () => postNui("close", {}));
$("btnDrawerClose").addEventListener("click", closeEditor);
$("btnRefresh").addEventListener("click", () => postNui("refresh", {}).then(() => toastMsg("Refreshed", "Ledger synced.", "ok")));

$("m_search").addEventListener("input", renderList);

$("btnCreateClear").addEventListener("click", () => {
  clearCreate();
  toastMsg("Cleared", "Create form reset.", "ok");
});

$("btnCreatePick").addEventListener("click", async () => {
  await postNui("pickLocation", { target: "create" });
});
$("btnCreateClearLoc").addEventListener("click", () => {
  state.createPickedCoords = null;
  $("c_loc").textContent = "Location: Player position";
  toastMsg("Cleared", "Picked location removed.", "ok");
});

$("btnEditPick").addEventListener("click", async () => {
  if (!state.selected) return;
  await postNui("pickLocation", { target: "edit" });
});
$("btnEditClearLoc").addEventListener("click", () => {
  state.editPickedCoords = null;
  $("e_loc").textContent = "Location: Keep existing";
  toastMsg("Cleared", "Picked location removed.", "ok");
});

$("btnCreate").addEventListener("click", async () => {
  const payload = payloadFromCreate();
  if (!payload.label) {
    toastMsg("Missing label", "Give it a name.", "err");
    return;
  }
  const res = await postNui("create", payload);
  if (res?.ok) {
    toastMsg("Created", "Ledger updated.", "ok");
    clearCreate();
    await postNui("refresh", {});
    setTab("manage");
  } else {
    toastMsg("Failed", res?.error || "Could not create.", "err");
  }
});

$("btnSave").addEventListener("click", async () => {
  if (!state.selected) return;
  const payload = payloadFromEdit();
  if (!payload.label) {
    toastMsg("Missing label", "Give it a name.", "err");
    return;
  }
  const res = await postNui("update", payload);
  if (res?.ok) {
    toastMsg("Saved", "Ledger revised.", "ok");
    await postNui("refresh", {});
    closeEditor();
  } else {
    toastMsg("Failed", res?.error || "Could not update.", "err");
  }
});

$("btnDelete").addEventListener("click", async () => {
  if (!state.selected) return;
  // Avoid native confirm() dialogs in NUI (can freeze). Use a 2-click arm/confirm instead.
  const btn = $("btnDelete");
  const now = Date.now();
  if (now > state.deleteArmedUntil) {
    state.deleteArmedUntil = now + 3500;
    btn.textContent = "Confirm delete";
    toastMsg("Confirm", "Click Delete again to burn this entry.", "warn");
    setTimeout(() => {
      if (Date.now() > state.deleteArmedUntil) {
        btn.textContent = "Delete";
      }
    }, 3600);
    return;
  }

  btn.disabled = true;
  const original = btn.textContent;
  btn.textContent = "Deleting...";
  const res = await postNui("delete", { id: Number(state.selected.id) }).catch(() => ({}));
  btn.disabled = false;
  btn.textContent = original === "Deleting..." ? "Delete" : original;
  state.deleteArmedUntil = 0;

  if (res?.ok) {
    toastMsg("Deleted", "Entry burned.", "ok");
    await postNui("refresh", {});
    closeEditor();
  } else {
    toastMsg("Failed", res?.error || "Could not delete.", "err");
  }
});

// Disable clicks when hidden (so game can be used).
document.body.style.pointerEvents = "none";

