(() => {
  "use strict";

  const STORAGE_KEYS = {
    chats: "geminiwatch_chats_v1",
    apiKey: "geminiwatch_api_key_v1",
    model: "geminiwatch_model_v1",
    concise: "geminiwatch_concise_v1"
  };

  const MODELS = [
    { id: "gemini-2.5-flash", short: "2.5 Flash" },
    { id: "gemini-2.5-flash-lite", short: "2.5 Lite" },
    { id: "gemini-2.5-pro", short: "2.5 Pro" }
  ];

  const MAX_CONTEXT_MESSAGES = 30;
  const DEFAULT_TITLE = "Novi chat";
  const WATCH_SYSTEM_PROMPT =
    "Odgovaraj jasno, korisno i sažeto jer korisnik čita odgovor na ekranu Apple Watcha ili mobitela. " +
    "Koristi kratke odlomke i izbjegavaj suvišno markdown formatiranje. " +
    "Odgovaraj na jeziku na kojem je korisnik pisao.";

  const state = {
    screen: "list",
    activeChatId: null,
    sessions: loadSessions(),
    apiKey: loadString(STORAGE_KEYS.apiKey, ""),
    model: loadModel(),
    concise: loadBool(STORAGE_KEYS.concise, true),
    sendingIds: new Set(),
    sessionErrors: {},
    settingsStatus: "",
    pendingDeleteId: null,
    pendingDeleteAll: false
  };

  const els = {
    btnLeft: document.getElementById("btn-left"),
    btnRight: document.getElementById("btn-right"),
    brandIcon: document.getElementById("brand-icon"),
    navTitle: document.getElementById("nav-title"),
    root: document.getElementById("view-root")
  };

  function makeId() {
    if (typeof crypto !== "undefined" && typeof crypto.randomUUID === "function") {
      return crypto.randomUUID();
    }
    return "id-" + Date.now().toString(36) + "-" + Math.random().toString(36).slice(2, 9);
  }

  function loadString(key, fallback) {
    try {
      const value = localStorage.getItem(key);
      return value === null ? fallback : value;
    } catch {
      return fallback;
    }
  }

  function loadBool(key, fallback) {
    try {
      const value = localStorage.getItem(key);
      if (value === null) return fallback;
      return value === "true";
    } catch {
      return fallback;
    }
  }

  function loadModel() {
    const saved = loadString(STORAGE_KEYS.model, MODELS[0].id);
    return MODELS.some((m) => m.id === saved) ? saved : MODELS[0].id;
  }

  function loadSessions() {
    try {
      const raw = localStorage.getItem(STORAGE_KEYS.chats);
      if (!raw) return [];
      const parsed = JSON.parse(raw);
      if (!Array.isArray(parsed)) return [];
      return sortSessions(parsed);
    } catch {
      return [];
    }
  }

  function saveSessions(sessions) {
    const sorted = sortSessions(sessions);
    state.sessions = sorted;
    try {
      localStorage.setItem(STORAGE_KEYS.chats, JSON.stringify(sorted));
    } catch {
      // Storage quota full or private mode
    }
  }

  function sortSessions(list) {
    return [...list].sort((a, b) => (b.updatedAt || 0) - (a.updatedAt || 0));
  }

  function findSession(id) {
    return state.sessions.find((s) => s.id === id) || null;
  }

  function makeAutoTitle(text) {
    const single = text.replace(/\s+/g, " ").trim();
    if (!single) return DEFAULT_TITLE;
    return single.length <= 36 ? single : single.slice(0, 36).trimEnd() + "…";
  }

  function getPreview(session) {
    const last = session.messages[session.messages.length - 1];
    if (!last) return "Nema poruka";
    const cleaned = last.text.replace(/\s+/g, " ").trim();
    return cleaned.length <= 80 ? cleaned : cleaned.slice(0, 80) + "…";
  }

  function formatShortDate(ts) {
    try {
      const d = new Date(ts);
      return d.toLocaleString("hr-HR", {
        day: "numeric",
        month: "short",
        hour: "2-digit",
        minute: "2-digit"
      });
    } catch {
      return "";
    }
  }

  function formatTime(ts) {
    try {
      return new Date(ts).toLocaleTimeString("hr-HR", {
        hour: "2-digit",
        minute: "2-digit"
      });
    } catch {
      return "";
    }
  }

  function createSession() {
    const now = Date.now();
    const created = {
      id: makeId(),
      title: DEFAULT_TITLE,
      model: state.model,
      messages: [],
      createdAt: now,
      updatedAt: now
    };
    saveSessions([created, ...state.sessions]);
    state.activeChatId = created.id;
    state.screen = "detail";
    render();
  }

  function appendMessage(sessionId, role, text) {
    const now = Date.now();
    const message = { id: makeId(), role, text, createdAt: now };
    const updatedSessions = state.sessions.map((s) => {
      if (s.id !== sessionId) return s;
      const shouldAutoTitle = s.title === DEFAULT_TITLE && role === "user" && s.messages.length === 0;
      return {
        ...s,
        title: shouldAutoTitle ? makeAutoTitle(text) : s.title,
        model: state.model,
        messages: [...s.messages, message],
        updatedAt: now
      };
    });
    saveSessions(updatedSessions);
  }

  function deleteSession(sessionId) {
    state.sendingIds.delete(sessionId);
    delete state.sessionErrors[sessionId];
    const remaining = state.sessions.filter((s) => s.id !== sessionId);
    saveSessions(remaining);
    if (state.activeChatId === sessionId) {
      state.activeChatId = null;
      state.screen = "list";
    }
    render();
  }

  function deleteAllSessions() {
    state.sendingIds.clear();
    state.sessionErrors = {};
    state.activeChatId = null;
    saveSessions([]);
    render();
  }

  function validateAPIKey(rawKey) {
    const trimmed = rawKey.trim();
    if (!trimmed) {
      return { ok: false, error: "Unesi Gemini API ključ u Postavkama." };
    }
    if (/[\s\u0000-\u001F]/.test(trimmed)) {
      return { ok: false, error: "API ključ sadrži neispravne razmake ili znakove." };
    }
    return { ok: true, key: trimmed };
  }

  async function callGemini(messages) {
    const keyCheck = validateAPIKey(state.apiKey);
    if (!keyCheck.ok) {
      throw { message: keyCheck.error, isAuth: true };
    }

    const url =
      "https://generativelanguage.googleapis.com/v1beta/models/" +
      encodeURIComponent(state.model) +
      ":generateContent";

    const recent = messages.slice(-MAX_CONTEXT_MESSAGES);
    const body = {
      contents: recent.map((m) => ({
        role: m.role === "user" ? "user" : "model",
        parts: [{ text: m.text }]
      }))
    };

    if (state.concise) {
      body.system_instruction = {
        parts: [{ text: WATCH_SYSTEM_PROMPT }]
      };
    }

    let response;
    try {
      response = await fetch(url, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": keyCheck.key
        },
        body: JSON.stringify(body)
      });
    } catch {
      throw { message: "Nema veze s internetom. Pokušaj ponovo.", isAuth: false };
    }

    const data = await response.json().catch(() => null);

    if (!response.ok) {
      const apiMsg = data?.error?.message || "";
      const lower = apiMsg.toLowerCase();
      if (
        response.status === 401 ||
        response.status === 403 ||
        (response.status === 400 && (lower.includes("api key") || lower.includes("api_key")))
      ) {
        throw { message: "Neispravan API ključ. Provjeri ključ u Postavkama.", isAuth: true };
      }
      if (response.status === 429) {
        throw { message: "Previše zahtjeva. Pokušaj ponovo za par sekundi.", isAuth: false };
      }
      throw {
        message: apiMsg ? `Greška (${response.status}): ${apiMsg}` : `Greška servera (${response.status}).`,
        isAuth: false
      };
    }

    const parts = data?.candidates?.[0]?.content?.parts;
    const replyText = Array.isArray(parts)
      ? parts.map((p) => p?.text || "").join("").trim()
      : "";

    if (!replyText) {
      throw { message: "Gemini nije vratio tekstualni odgovor.", isAuth: false };
    }

    return replyText;
  }

  async function requestReply(sessionId) {
    const snapshot = findSession(sessionId);
    if (!snapshot || state.sendingIds.has(sessionId)) return;

    delete state.sessionErrors[sessionId];
    state.sendingIds.add(sessionId);
    render();
    scrollToBottom();

    try {
      const reply = await callGemini(snapshot.messages);
      if (!findSession(sessionId)) return;
      appendMessage(sessionId, "model", reply);
    } catch (err) {
      if (findSession(sessionId)) {
        state.sessionErrors[sessionId] = {
          message: err?.message || "Nepoznata greška pri slanju.",
          isAuth: Boolean(err?.isAuth)
        };
      }
    } finally {
      state.sendingIds.delete(sessionId);
      render();
      scrollToBottom();
    }
  }

  async function sendMessage(sessionId, rawText) {
    const trimmed = rawText.trim();
    if (!trimmed || state.sendingIds.has(sessionId)) return;
    appendMessage(sessionId, "user", trimmed);
    await requestReply(sessionId);
  }

  function scrollToBottom() {
    requestAnimationFrame(() => {
      window.scrollTo({ top: document.body.scrollHeight, behavior: "smooth" });
    });
  }

  function el(tag, className, text) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined) node.textContent = text;
    return node;
  }

  function renderTopBar() {
    const hasKey = Boolean(state.apiKey.trim());

    if (state.screen === "list") {
      els.btnLeft.className = "icon-btn invisible";
      els.btnLeft.textContent = "";
      els.btnLeft.onclick = null;

      els.brandIcon.classList.remove("hidden");
      els.navTitle.textContent = "Gemini";

      els.btnRight.className = hasKey ? "icon-btn" : "icon-btn warn";
      els.btnRight.textContent = hasKey ? "⚙" : "🔑";
      els.btnRight.setAttribute("aria-label", "Postavke");
      els.btnRight.onclick = () => {
        state.settingsStatus = "";
        state.screen = "settings";
        render();
      };
      return;
    }

    els.brandIcon.classList.add("hidden");
    els.btnLeft.className = "icon-btn";
    els.btnLeft.textContent = "‹";
    els.btnLeft.setAttribute("aria-label", "Natrag");
    els.btnLeft.onclick = () => {
      state.screen = "list";
      render();
    };

    if (state.screen === "detail") {
      const chat = findSession(state.activeChatId);
      els.navTitle.textContent = chat ? chat.title : "Chat";
      els.btnRight.className = hasKey ? "icon-btn" : "icon-btn warn";
      els.btnRight.textContent = "⚙";
      els.btnRight.onclick = () => {
        state.settingsStatus = "";
        state.screen = "settings";
        render();
      };
    } else {
      els.navTitle.textContent = "Postavke";
      els.btnRight.className = "icon-btn invisible";
      els.btnRight.textContent = "";
      els.btnRight.onclick = null;
    }
  }

  function renderListView() {
    const frag = document.createDocumentFragment();

    if (!state.apiKey.trim()) {
      const alertBtn = el("button", "alert-card");
      alertBtn.type = "button";
      alertBtn.append(
        el("div", "alert-title", "🔑 Postavi Gemini API ključ"),
        el("div", "alert-sub", "Unesi ključ jednom — sprema se samo na tvoj uređaj.")
      );
      alertBtn.onclick = () => {
        state.settingsStatus = "";
        state.screen = "settings";
        render();
      };
      frag.append(alertBtn);
    }

    const newBtn = el("button", "btn-primary", "✏️ Novi chat");
    newBtn.type = "button";
    newBtn.onclick = createSession;
    frag.append(newBtn);

    if (state.sessions.length === 0) {
      const empty = el("div", "empty-state");
      empty.append(
        el("div", "empty-icon", "✦"),
        el("div", "", "Još nema chatova. Pokreni novi chat i sve poruke će ostati spremljene ovdje.")
      );
      frag.append(empty);
    } else {
      frag.append(el("div", "section-label", `Povijest (${state.sessions.length})`));
      const list = el("div", "chat-list");

      for (const session of state.sessions) {
        const row = el("div", "chat-row");

        const openBtn = el("button", "chat-open-btn");
        openBtn.type = "button";
        openBtn.append(
          el("div", "chat-title", session.title),
          el("div", "chat-preview", getPreview(session))
        );

        const meta = el("div", "chat-meta");
        meta.append(
          el("span", "chat-count", `💬 ${session.messages.length}`),
          el("span", "", formatShortDate(session.updatedAt))
        );
        openBtn.append(meta);
        openBtn.onclick = () => {
          state.activeChatId = session.id;
          state.screen = "detail";
          render();
          scrollToBottom();
        };

        const isConfirming = state.pendingDeleteId === session.id;
        const delBtn = el("button", "chat-del-btn", isConfirming ? "✓" : "🗑");
        delBtn.type = "button";
        delBtn.setAttribute("aria-label", isConfirming ? "Potvrdi brisanje" : "Obriši chat");
        if (isConfirming) {
          delBtn.style.background = "var(--red)";
          delBtn.style.color = "#ffffff";
        }
        delBtn.onclick = () => {
          if (state.pendingDeleteId === session.id) {
            state.pendingDeleteId = null;
            deleteSession(session.id);
          } else {
            state.pendingDeleteId = session.id;
            render();
          }
        };

        row.append(openBtn, delBtn);
        list.append(row);
      }

      frag.append(list);
    }

    els.root.replaceChildren(frag);
  }

  function renderDetailView() {
    const chat = findSession(state.activeChatId);
    if (!chat) {
      state.screen = "list";
      render();
      return;
    }

    const isSending = state.sendingIds.has(chat.id);
    const err = state.sessionErrors[chat.id] || null;
    const frag = document.createDocumentFragment();
    const wrap = el("div", "messages-wrap");

    if (chat.messages.length === 0) {
      const empty = el("div", "empty-state");
      empty.append(
        el("div", "empty-icon", "🎙️"),
        el("div", "", "Reci ili napiši poruku za Gemini.")
      );
      wrap.append(empty);
    } else {
      for (const msg of chat.messages) {
        const isUser = msg.role === "user";
        const row = el("div", `bubble-row ${isUser ? "user" : "model"}`);
        row.append(
          el("div", "bubble-sender", isUser ? "Ti" : "✦ Gemini"),
          el("div", "bubble", msg.text),
          el("div", "bubble-time", formatTime(msg.createdAt))
        );
        wrap.append(row);
      }
    }

    if (isSending) {
      wrap.append(el("div", "typing-pill", "Gemini razmišlja…"));
    }

    if (err) {
      const box = el("div", "error-box");
      box.append(el("div", "", err.message));
      const actions = el("div", "error-actions");

      if (err.isAuth || !state.apiKey.trim()) {
        const settingsBtn = el("button", "small-btn", "Postavke");
        settingsBtn.type = "button";
        settingsBtn.onclick = () => {
          state.settingsStatus = "";
          state.screen = "settings";
          render();
        };
        actions.append(settingsBtn);
      }

      const lastMsg = chat.messages[chat.messages.length - 1];
      if (!isSending && lastMsg && lastMsg.role === "user" && state.apiKey.trim()) {
        const retryBtn = el("button", "small-btn", "Pokušaj ponovo");
        retryBtn.type = "button";
        retryBtn.onclick = () => requestReply(chat.id);
        actions.append(retryBtn);
      }

      if (actions.childNodes.length > 0) {
        box.append(actions);
      }
      wrap.append(box);
    }

    frag.append(wrap);

    const form = el("form", "composer");
    const input = el("input", "text-input");
    input.type = "text";
    input.placeholder = "Pitaj Gemini…";
    input.disabled = isSending;
    input.autocomplete = "off";

    const sendBtn = el("button", "btn-primary solid", isSending ? "Šaljem…" : "Pošalji");
    sendBtn.type = "submit";
    sendBtn.disabled = isSending;

    form.onsubmit = (e) => {
      e.preventDefault();
      const text = input.value;
      if (!text.trim() || isSending) return;
      input.value = "";
      sendMessage(chat.id, text);
    };

    form.append(input, sendBtn);
    frag.append(form);

    els.root.replaceChildren(frag);
  }

  function renderSettingsView() {
    const frag = document.createDocumentFragment();
    const hasKey = Boolean(state.apiKey.trim());

    // API Key Card
    const keyCard = el("div", "card");
    const status = el(
      "div",
      `status-row ${hasKey ? "status-ok" : "status-warn"}`,
      hasKey ? "✓ API ključ spremljen" : "⚠ Ključ nije postavljen"
    );
    keyCard.append(status);

    const keyInput = el("input", "text-input");
    keyInput.type = "password";
    keyInput.placeholder = "Zalijepi API ključ (AQ. ili AIza…)";
    keyInput.autocomplete = "off";
    keyInput.autocapitalize = "off";
    keyInput.spellcheck = false;

    const saveBtn = el("button", "btn-primary solid", "Spremi ključ");
    saveBtn.type = "button";
    saveBtn.style.marginTop = "8px";
    saveBtn.onclick = () => {
      const check = validateAPIKey(keyInput.value);
      if (!check.ok) {
        state.settingsStatus = check.error;
        render();
        return;
      }
      state.apiKey = check.key;
      try {
        localStorage.setItem(STORAGE_KEYS.apiKey, check.key);
      } catch {
        // Ignore storage failure
      }
      for (const [id, err] of Object.entries(state.sessionErrors)) {
        if (err.isAuth) delete state.sessionErrors[id];
      }
      state.settingsStatus = "Ključ je spremljen lokalno na ovom uređaju.";
      render();
    };

    keyCard.append(keyInput, saveBtn);

    if (hasKey) {
      const clearBtn = el("button", "btn-danger", "Ukloni ključ");
      clearBtn.type = "button";
      clearBtn.style.marginTop = "8px";
      clearBtn.onclick = () => {
        state.apiKey = "";
        try {
          localStorage.removeItem(STORAGE_KEYS.apiKey);
        } catch {
          // Ignore
        }
        state.settingsStatus = "Ključ je uklonjen.";
        render();
      };
      keyCard.append(clearBtn);
    }

    if (state.settingsStatus) {
      keyCard.append(el("p", "hint-text", state.settingsStatus));
    }

    keyCard.append(
      el("p", "hint-text", "Ključ ostaje isključivo na tvom uređaju i šalje se samo Google Gemini API-ju.")
    );
    frag.append(keyCard);

    // Model & Behavior Card
    const modelCard = el("div", "card");
    modelCard.append(el("div", "section-label", "Model"));

    const grid = el("div", "model-grid");
    for (const m of MODELS) {
      const pill = el("button", `model-pill ${state.model === m.id ? "active" : ""}`, m.short);
      pill.type = "button";
      pill.onclick = () => {
        state.model = m.id;
        try {
          localStorage.setItem(STORAGE_KEYS.model, m.id);
        } catch {
          // Ignore
        }
        render();
      };
      grid.append(pill);
    }
    modelCard.append(grid);

    const toggleRow = el("div", "toggle-row");
    toggleRow.append(el("span", "", "Kratki odgovori za sat"));
    const toggleBtn = el("button", `toggle-btn ${state.concise ? "on" : ""}`);
    toggleBtn.type = "button";
    toggleBtn.setAttribute("aria-pressed", String(state.concise));
    toggleBtn.append(el("span", "toggle-knob"));
    toggleBtn.onclick = () => {
      state.concise = !state.concise;
      try {
        localStorage.setItem(STORAGE_KEYS.concise, String(state.concise));
      } catch {
        // Ignore
      }
      render();
    };
    toggleRow.append(toggleBtn);
    modelCard.append(toggleRow);
    frag.append(modelCard);

    // Danger Zone Card
    const dataCard = el("div", "card");
    const delAllBtn = el(
      "button",
      "btn-danger",
      state.pendingDeleteAll ? "Klikni opet za potvrdu brisanja" : "Obriši sve chatove"
    );
    delAllBtn.type = "button";
    delAllBtn.disabled = state.sessions.length === 0;
    delAllBtn.onclick = () => {
      if (state.pendingDeleteAll) {
        state.pendingDeleteAll = false;
        deleteAllSessions();
      } else {
        state.pendingDeleteAll = true;
        render();
      }
    };
    dataCard.append(delAllBtn);
    frag.append(dataCard);

    els.root.replaceChildren(frag);
  }

  function render() {
    renderTopBar();
    if (state.screen === "list") {
      renderListView();
    } else if (state.screen === "detail") {
      renderDetailView();
    } else {
      renderSettingsView();
    }
  }

  render();
})();
