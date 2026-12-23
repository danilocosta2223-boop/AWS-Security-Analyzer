// ==========================================
// CyberCheck PRO - Auditoria
// Coração do sistema: um único resultado real da API alimenta
// cards, histórico, dashboard e PDF. Nada é inventado.
// ==========================================

const API_BASE_URL = "https://aws-security-analyzer.onrender.com";
const STORAGE_KEY = "cybershield_audit_history_v1";
const THEME_STORAGE_KEY = "cybershield_theme";
const SYNC_CHANNEL_NAME = "cybercheck_audit_sync_channel";

const AUDIT_ENDPOINTS = {
  health: `${API_BASE_URL}/health`,
  post: `${API_BASE_URL}/api/v1/Analises`,
  history: `${API_BASE_URL}/api/v1/Analises`,
  pdf: (id) => `${API_BASE_URL}/api/v1/Analises/${id}/pdf`
};

const REQUEST_TIMEOUTS_MS = {
  health: 30000,
  post: 60000,
  history: 30000,
  pdf: 30000
};

const elements = {
  auditForm: document.getElementById("auditForm"),
  targetInput: document.getElementById("urlInput"),
  runAuditBtn: document.getElementById("runAuditBtn"),
  exportPdfBtn: document.getElementById("exportPdfBtn"),
  quickUrlButtons: document.querySelectorAll(".quick-targets .quick-url-btn"),
  themeToggleBtn: document.getElementById("themeToggle"),
  auditThemeLink: document.getElementById("audit-theme-css"),
  healthStatus: document.getElementById("apiStatus"),
  apiVersion: document.getElementById("apiVersion"),
  backendType: document.getElementById("backendType"),
  scoreValue: document.getElementById("scoreValue"),
  gradeValue: document.getElementById("gradeValue"),
  riskValue: document.getElementById("riskValue"),
  analysisTime: document.getElementById("analysisTime"),
  loadingBox: document.getElementById("loading"),
  virusTotalStatus: document.getElementById("virusTotalStatus"),
  sslStatus: document.getElementById("sslStatus"),
  whoisStatus: document.getElementById("whoisStatus"),
  technologyList: document.getElementById("technologyList"),
  reconStatus: document.getElementById("reconStatus"),
  dnsStatus: document.getElementById("dnsStatus"),
  headersStatus: document.getElementById("headersStatus"),
  jsonResult: document.getElementById("jsonResult"),
  historyList: document.getElementById("historyList")
};

let currentAuditEntry = null;
let auditoriaEmExecucao = false;
const syncChannel = "BroadcastChannel" in window
  ? new BroadcastChannel(SYNC_CHANNEL_NAME)
  : null;

// ==========================================
// Utilitários, progresso e tema
// ==========================================

function pickValue(obj, keys, fallback = undefined) {
  if (!obj || typeof obj !== "object") return fallback;
  for (const key of keys) {
    if (obj[key] !== undefined && obj[key] !== null) return obj[key];
  }
  return fallback;
}

function clampScore(value) {
  const numeric = Number(value);
  if (!Number.isFinite(numeric)) return 0;
  return Math.max(0, Math.min(100, Math.round(numeric)));
}

function formatElapsedSeconds(elapsedMs) {
  return elapsedMs ? `${(elapsedMs / 1000).toFixed(2)}s` : "--";
}

function escapeHtml(value) {
  return String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

function normalizarTexto(valor) {
  return String(valor || "")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase();
}

function applyAuditTheme(theme) {
  const normalized = theme === "light" ? "light" : "dark";
  document.documentElement.dataset.theme = normalized;
  document.body.dataset.theme = normalized;
  const prefix = normalized === "light" ? "../styles-light/" : "../styles-dark/";
  const arquivosTema = {
    "theme-normalize-css": "normalize.css",
    "theme-global-css": "global.css",
    "audit-theme-css": "audit.css",
    "theme-desktop-css": "desktop.css",
    "theme-mobile-css": "mobile.css"
  };
  Object.entries(arquivosTema).forEach(([id, arquivo]) => {
    const link = document.getElementById(id);
    if (link) link.href = prefix + arquivo;
  });
  try {
    localStorage.setItem(THEME_STORAGE_KEY, normalized);
  } catch (err) {
    console.warn("[CyberCheck] Tema não salvo:", err?.message || err);
  }
}

function toggleAuditTheme() {
  const current = document.body.dataset.theme === "light" ? "light" : "dark";
  applyAuditTheme(current === "dark" ? "light" : "dark");
}

function setAuditProgress(percent, statusText, completed = false, isError = false) {
  const box = document.getElementById("auditProgressBox") || elements.loadingBox;
  const fill = document.getElementById("auditProgressFill") ||
    box?.querySelector("[data-progress-fill], .progress-fill, .audit-progress-fill");
  const label = document.getElementById("auditProgressText") ||
    box?.querySelector("[data-progress-text], .progress-text, .audit-progress-text");
  const pctEl = document.getElementById("auditProgressPercent") ||
    box?.querySelector("[data-progress-percent], .progress-percent, .audit-progress-percent");
  const isDone = Boolean(completed || percent >= 100);
  const safePct = isDone ? 100 : Math.max(0, Math.min(100, Math.round(percent)));

  if (box) {
    box.classList.remove("is-hidden", "hidden");
    box.style.display = "flex";
    box.classList.toggle("is-complete", isDone && !isError);
    box.classList.toggle("is-error", isError);
  }
  if (fill) fill.style.width = `${safePct}%`;
  const progressBox = document.getElementById("auditProgressBox");
  if (progressBox) progressBox.setAttribute("aria-valuenow", String(safePct));
  if (pctEl) pctEl.textContent = `${safePct}%`;
  if (label && statusText) label.textContent = statusText;
}

function resetScoreBeforeAudit() {
  if (elements.scoreValue) elements.scoreValue.textContent = "0";
  if (elements.gradeValue) elements.gradeValue.textContent = "Aguardando análise...";
  if (elements.riskValue) elements.riskValue.textContent = "--";
  if (elements.analysisTime) elements.analysisTime.textContent = "--";
}

// ==========================================
// Saúde da API
// ==========================================

async function checkApiHealth() {
  if (!elements.healthStatus) return false;
  elements.healthStatus.textContent = "Verificando API...";

  const controller = new AbortController();
  const timeoutId = setTimeout(() => controller.abort(), REQUEST_TIMEOUTS_MS.health);

  try {
    const response = await fetch(AUDIT_ENDPOINTS.health, {
      method: "GET",
      headers: { "Accept": "application/json" },
      signal: controller.signal
    });

    if (response.ok) {
      const data = await response.json().catch(() => null);
      elements.healthStatus.textContent = "API Online";
      if (elements.apiVersion) {
        elements.apiVersion.textContent =
          `Aplicação: ${pickValue(data, ["application", "Application"], "CyberCheck PRO API")}`;
      }
      if (elements.backendType) {
        elements.backendType.textContent =
          `Timestamp: ${pickValue(data, ["timestamp", "Timestamp"], new Date().toISOString())}`;
      }
      return true;
    }
  } catch (error) {
    console.warn("[CyberCheck] Health check falhou:", error?.message || error);
  } finally {
    clearTimeout(timeoutId);
  }

  elements.healthStatus.textContent = "API Offline ou iniciando";
  return false;
}

// ==========================================
// Requisição real de auditoria (POST, sem SSE morto)
// ==========================================

function normalizeTargetUrl(rawTarget) {
  const trimmed = String(rawTarget || "").trim();
  if (!trimmed) return "";
  return /^https?:\/\//i.test(trimmed) ? trimmed : `https://${trimmed}`;
}

async function executeAuditoriaPost(normalizedUrl) {
  const controller = new AbortController();
  const timeoutId = setTimeout(() => controller.abort(), REQUEST_TIMEOUTS_MS.post);

  try {
    const response = await fetch(AUDIT_ENDPOINTS.post, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Accept": "application/json"
      },
      body: JSON.stringify({ url: normalizedUrl }),
      signal: controller.signal
    });

    if (!response.ok) {
      const texto = await response.text();
      let mensagem = `Falha na API (${response.status}).`;
      try {
        const erro = JSON.parse(texto);
        mensagem = erro.erro || erro.message || erro.title || mensagem;
      } catch (_) {
        if (texto) mensagem = texto.slice(0, 500);
      }
      throw new Error(mensagem);
    }

    return await response.json();
  } catch (error) {
    if (error.name === "AbortError") {
      throw new Error("Tempo limite excedido ao aguardar resposta da API no Render.");
    }
    throw error;
  } finally {
    clearTimeout(timeoutId);
  }
}

async function executeAuditoria(target) {
  return executeAuditoriaPost(normalizeTargetUrl(target));
}

// ==========================================
// Normalização: contrato único para tela, histórico e PDF
// notaRisco do C# soma impactos: maior = mais risco.
// score exibido = segurança = 100 - notaRisco.
// ==========================================

function interpretarPassou(valor) {
  if (valor === true || valor === 1) return true;
  if (valor === false || valor === 0) return false;
  const texto = String(valor ?? "").trim().toLowerCase();
  if (texto === "true" || texto === "1" || texto === "ok") return true;
  if (texto === "false" || texto === "0" || texto === "falha") return false;
  return null;
}

function normalizarResultados(rawData) {
  const base = pickValue(rawData, ["resultados", "Resultados"], []);
  const itens = Array.isArray(base) ? [...base] : [];
  const modulos = [
    ["ssl", "SSL/TLS"], ["dns", "DNS"], ["headers", "Cabeçalhos"],
    ["virustotal", "Reputação"], ["whois", "WHOIS"], ["recon", "Reconhecimento"],
    ["technologies", "Tecnologias"], ["tecnologias", "Tecnologias"]
  ];
  for (const [chave, categoria] of modulos) {
    const valor = pickValue(rawData, [chave, chave[0].toUpperCase() + chave.slice(1)], null);
    if (valor === null) continue;
    const jaExiste = itens.some((item) =>
      normalizarTexto(pickValue(item, ["categoria", "Categoria"], "")).includes(normalizarTexto(categoria).split("/")[0])
    );
    if (jaExiste) continue;
    if (typeof valor === "object") {
      itens.push({
        categoria,
        passou: pickValue(valor, ["passou", "Passou", "ok", "Ok"], null),
        impactoNota: pickValue(valor, ["impactoNota", "ImpactoNota", "impacto"], 0),
        detalhe: pickValue(valor, ["detalhe", "Detalhe", "status", "Status"], JSON.stringify(valor))
      });
    } else {
      itens.push({ categoria, passou: null, impactoNota: 0, detalhe: String(valor) });
    }
  }
  const conhecidos = ["HTTPS", "Certificado SSL", "DNS", "Cabeçalhos", "Cookies", "Reputação"];
  for (const categoria of conhecidos) {
    const existe = itens.some((item) =>
      normalizarTexto(pickValue(item, ["categoria", "Categoria"], ""))
        .includes(normalizarTexto(categoria).split(" ")[0])
    );
    if (!existe) {
      itens.push({
        categoria,
        passou: null,
        impactoNota: 0,
        detalhe: "Não verificado nesta auditoria."
      });
    }
  }
  return itens;
}

function gradeFromScore(score) {
  if (score >= 90) return "A";
  if (score >= 75) return "B";
  if (score >= 60) return "C";
  if (score >= 40) return "D";
  return "F";
}

function normalizeAuditResult(target, rawData, elapsedMs = 0) {
  const notaRisco = pickValue(rawData, ["notaRisco", "NotaRisco"], null);
  const notaRiscoNumero = Number(notaRisco);
  const score = notaRisco === null || !Number.isFinite(notaRiscoNumero)
    ? clampScore(pickValue(rawData, ["score", "Score"], 0))
    : clampScore(100 - notaRiscoNumero);

  const resultados = normalizarResultados(rawData);

  return {
    id: pickValue(
      rawData,
      ["id", "Id"],
      `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`
    ),
    target: pickValue(rawData, ["url", "Url"], normalizeTargetUrl(target)),
    score,
    notaRisco: Number.isFinite(notaRiscoNumero) ? notaRiscoNumero : null,
    grade: gradeFromScore(score),
    risk: pickValue(rawData, ["nivelRisco", "NivelRisco"], "--"),
    timestamp: pickValue(rawData, ["dataCriacao", "DataCriacao"], new Date().toISOString()),
    elapsedMs: elapsedMs || pickValue(rawData, ["tempoRespostaMs", "TempoRespostaMs"], 0),
    statusCodeHttp: pickValue(rawData, ["statusCodeHttp", "StatusCodeHttp"], null),
    resultados: Array.isArray(resultados) ? resultados : [],
    details: rawData
  };
}

function getAuditHistory() {
  try {
    const parsed = JSON.parse(localStorage.getItem(STORAGE_KEY) || "[]");
    return Array.isArray(parsed) ? parsed : [];
  } catch (_) {
    return [];
  }
}

function saveAuditHistory(history) {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(history.slice(0, 25)));
  } catch (err) {
    console.warn("[CyberCheck] Histórico local não salvo:", err?.message || err);
  }
  syncChannel?.postMessage({ type: "history-updated" });
}

function addToHistory(entry) {
  const history = [entry, ...getAuditHistory().filter(
    (item) => String(item.id) !== String(entry.id)
  )].slice(0, 25);
  saveAuditHistory(history);
  return history;
}

// ==========================================
// Explicação técnica de cada achado
// ==========================================

function explicarAchado(item) {
  const categoria = String(pickValue(item, ["categoria", "Categoria"], "Categoria"));
  const detalhe = String(pickValue(item, ["detalhe", "Detalhe"], ""));
  const passou = interpretarPassou(pickValue(item, ["passou", "Passou"], null));
  const impacto = Number(pickValue(item, ["impactoNota", "ImpactoNota"], 0)) || 0;
  const texto = normalizarTexto(`${categoria} ${detalhe}`);

  let prioridade = passou === null ? "Não verificado" : passou ? "Informativa" : impacto >= 30 ? "Crítica" : impacto >= 20 ? "Alta" : impacto >= 10 ? "Média" : "Baixa";
  let risco = "Configuração abaixo do esperado pode aumentar exposição do site.";
  let correcao = "Revisar a configuração indicada e repetir a auditoria.";

  if (texto.includes("https") || texto.includes("certificado")) {
    prioridade = passou === null ? "Não verificado" : passou ? "Informativa" : impacto >= 30 ? "Crítica" : "Alta";
    risco = "Sem HTTPS válido, dados podem ser interceptados ou alterados no caminho.";
    correcao = "Ativar HTTPS, renovar certificado válido e redirecionar HTTP para HTTPS.";
  } else if (texto.includes("strict-transport") || texto.includes("hsts")) {
    risco = "Navegador pode aceitar voltar para HTTP e sofrer downgrade.";
    correcao = "Adicionar Strict-Transport-Security com max-age adequado após HTTPS estável.";
  } else if (texto.includes("content-security-policy") || texto.includes("csp")) {
    risco = "Sem CSP, scripts injetados têm menos barreiras para executar.";
    correcao = "Criar Content-Security-Policy restritiva e testar em modo report-only antes.";
  } else if (texto.includes("x-frame")) {
    risco = "Página pode ser embutida em outro site para clickjacking.";
    correcao = "Adicionar X-Frame-Options ou frame-ancestors na CSP.";
  } else if (texto.includes("x-content-type")) {
    risco = "Navegador pode interpretar arquivo com tipo diferente do declarado.";
    correcao = "Adicionar X-Content-Type-Options: nosniff.";
  } else if (texto.includes("referrer")) {
    risco = "URLs internas podem vazar para sites externos pelo cabeçalho Referer.";
    correcao = "Definir Referrer-Policy, por exemplo strict-origin-when-cross-origin.";
  } else if (texto.includes("spf")) {
    risco = "Sem SPF correto, fica mais fácil falsificar e-mail do domínio.";
    correcao = "Publicar registro SPF apenas com remetentes autorizados e política final restritiva.";
  } else if (texto.includes("dmarc")) {
    risco = "Sem DMARC, domínio não orienta como tratar e-mail falsificado.";
    correcao = "Publicar DMARC começando em monitoramento e evoluir para quarantine/reject.";
  } else if (texto.includes("dns")) {
    risco = "Configuração DNS incompleta pode afetar confiança e entrega de e-mail.";
    correcao = "Conferir registros DNS do domínio e corrigir o item apontado.";
  } else if (texto.includes("cookie")) {
    risco = "Cookie sem Secure/HttpOnly/SameSite pode ser roubado ou usado em requisição forjada.";
    correcao = "Marcar cookies sensíveis com Secure, HttpOnly e SameSite adequado.";
  } else if (texto.includes("reputacao") || texto.includes("virustotal")) {
    prioridade = passou === null ? "Não verificado" : passou ? "Informativa" : impacto >= 20 ? "Alta" : "Média";
    risco = "Reputação ruim pode indicar domínio associado a abuso ou malware.";
    correcao = "Investigar detecções, limpar comprometimento e pedir revisão aos fornecedores.";
  } else if (texto.includes("redirecionamento")) {
    risco = "Redirecionamentos excessivos ou inseguros prejudicam confiança e desempenho.";
    correcao = "Reduzir saltos e garantir destino final HTTPS confiável.";
  } else if (texto.includes("status http")) {
    risco = "Resposta HTTP de erro indica indisponibilidade ou configuração incorreta.";
    correcao = "Corrigir rota/servidor para responder com sucesso na URL auditada.";
  }

  return { categoria, detalhe, passou, impacto, prioridade, risco, correcao };
}

function categoriaTexto(resultados, termos) {
  const achados = resultados
    .map(explicarAchado)
    .filter((item) => termos.some((termo) => normalizarTexto(item.categoria).includes(termo)));

  return achados.map((item) =>
    `${item.passou === null ? "NÃO VERIFICADO" : item.passou ? "OK" : "FALHA"} - ${item.categoria}: ${item.detalhe} (impacto ${item.impacto})`
  ).join(" | ");
}

// ==========================================
// Renderização dos cards e histórico
// ==========================================

function renderAuditResult(entry) {
  if (!entry) return;
  currentAuditEntry = entry;

  if (elements.scoreValue) elements.scoreValue.textContent = String(entry.score);
  if (elements.gradeValue) elements.gradeValue.textContent = `Nota ${entry.grade}`;
  if (elements.riskValue) elements.riskValue.textContent = entry.risk;
  if (elements.analysisTime) {
    elements.analysisTime.textContent = formatElapsedSeconds(entry.elapsedMs);
  }

  const resultados = entry.resultados || [];
  if (resultados.length > 0) {
    if (elements.sslStatus) {
      elements.sslStatus.textContent =
        categoriaTexto(resultados, ["https", "certificado"]) || "Sem resultado SSL/TLS.";
    }
    if (elements.dnsStatus) {
      elements.dnsStatus.textContent =
        categoriaTexto(resultados, ["dns", "spf", "dmarc"]) || "Sem resultado DNS.";
    }
    if (elements.headersStatus) {
      elements.headersStatus.textContent =
        categoriaTexto(resultados, ["cabecalho", "cabe", "headers"]) ||
        "Sem resultado de cabeçalhos.";
    }
    if (elements.virusTotalStatus) {
      elements.virusTotalStatus.textContent =
        categoriaTexto(resultados, ["reputacao", "virustotal"]) ||
        "Reputação não configurada.";
    }
    if (elements.reconStatus) {
      elements.reconStatus.textContent =
        categoriaTexto(resultados, ["redirecionamento", "status http", "cookies"]) ||
        "Sem resultado de redirecionamento/status/cookies.";
    }
    if (elements.whoisStatus) {
      elements.whoisStatus.textContent =
        `HTTP ${entry.statusCodeHttp ?? "--"} | Tempo de resposta: ${entry.elapsedMs || "--"} ms`;
    }
    if (elements.technologyList) {
      elements.technologyList.textContent = resultados
        .map((item) => pickValue(item, ["categoria", "Categoria"], "Categoria"))
        .join(" | ");
    }
  }

  const definirBadge = (id, termos) => {
    const badge = document.getElementById(id);
    if (!badge) return;
    const achados = resultados.map(explicarAchado).filter((item) =>
      termos.some((termo) => normalizarTexto(item.categoria).includes(termo))
    );
    if (!achados.length || achados.every((item) => item.passou === null)) {
      badge.textContent = "Não verificado";
      badge.dataset.status = "unknown";
    } else if (achados.some((item) => item.passou === false)) {
      badge.textContent = "Atenção";
      badge.dataset.status = "warning";
    } else {
      badge.textContent = "Aprovado";
      badge.dataset.status = "ok";
    }
  };
  definirBadge("virusTotalBadge", ["reputacao", "virustotal"]);
  definirBadge("sslBadge", ["https", "certificado"]);
  definirBadge("dnsBadge", ["dns", "spf", "dmarc"]);
  definirBadge("headersBadge", ["cabecalho", "cabe", "headers"]);
  definirBadge("reconBadge", ["redirecionamento", "status http", "cookies"]);
  if (elements.exportPdfBtn) elements.exportPdfBtn.disabled = false;
  if (elements.jsonResult) {
    elements.jsonResult.textContent = JSON.stringify(entry.details, null, 2);
  }
}

function renderHistory(history) {
  if (!elements.historyList) return;
  if (!history.length) {
    elements.historyList.innerHTML = "<li>Nenhuma auditoria ainda.</li>";
    return;
  }

  elements.historyList.innerHTML = history.map((item) => `
    <li>
      <button type="button" data-history-id="${escapeHtml(item.id)}">
        ${escapeHtml(item.target)} - Nota ${escapeHtml(item.score)} - Risco ${escapeHtml(item.risk)}
      </button>
    </li>
  `).join("");

  elements.historyList.querySelectorAll("[data-history-id]").forEach((button) => {
    button.addEventListener("click", () => {
      const item = history.find((entry) => String(entry.id) === button.dataset.historyId);
      if (item) renderAuditResult(item);
    });
  });
}

async function carregarHistoricoServidor() {
  try {
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), REQUEST_TIMEOUTS_MS.history);
    let response;
    try {
      response = await fetch(`${AUDIT_ENDPOINTS.history}?limite=25`, {
        headers: { "Accept": "application/json" },
        signal: controller.signal
      });
    } finally {
      clearTimeout(timeoutId);
    }

    if (!response.ok) return;
    const dados = await response.json();
    if (!Array.isArray(dados) || dados.length === 0) return;

    const itensServidor = dados.map((item) => normalizeAuditResult(
      pickValue(item, ["url", "Url"], ""),
      item,
      pickValue(item, ["tempoRespostaMs", "TempoRespostaMs"], 0)
    ));
    const idsServidor = new Set(itensServidor.map((item) => String(item.id)));
    const itensLocais = getAuditHistory().filter(
      (item) => !idsServidor.has(String(item.id))
    );
    const itens = [...itensServidor, ...itensLocais]
      .sort((a, b) => new Date(b.timestamp) - new Date(a.timestamp))
      .slice(0, 25);

    renderHistory(itens);
    if (!currentAuditEntry) renderAuditResult(itens[0]);
  } catch (error) {
    console.warn("[CyberCheck] Histórico do servidor indisponível:", error?.message || error);
  }
}

// ==========================================
// Execução da auditoria
// ==========================================

async function handleRunAudit(event) {
  event?.preventDefault();
  if (auditoriaEmExecucao) return;
  const target = elements.targetInput?.value?.trim();
  if (!target) return;
  auditoriaEmExecucao = true;

  resetScoreBeforeAudit();
  if (elements.runAuditBtn) elements.runAuditBtn.disabled = true;
  setAuditProgress(15, "Conectando à API CyberCheck PRO...", false);

  const inicio = performance.now();
  try {
    setAuditProgress(45, "Analisando HTTPS, DNS, cabeçalhos e reputação...", false);
    const rawData = await executeAuditoria(target);
    const elapsedMs = Math.round(performance.now() - inicio);
    const entry = normalizeAuditResult(target, rawData, elapsedMs);

    setAuditProgress(85, "Organizando resultado e histórico...", false);
    const updatedHistory = addToHistory(entry);
    renderAuditResult(entry);
    renderHistory(updatedHistory);
    carregarHistoricoServidor();
    setAuditProgress(100, "Auditoria concluída.", true);
  } catch (error) {
    setAuditProgress(0, `Falha na auditoria: ${error.message}`, false, true);
    if (elements.jsonResult) elements.jsonResult.textContent = `Erro: ${error.message}`;
  } finally {
    auditoriaEmExecucao = false;
    if (elements.runAuditBtn) elements.runAuditBtn.disabled = false;
  }
}

// ==========================================
// PDF: back-end validado primeiro; local detalhado como reserva
// ==========================================

function paletteForRisk(risk) {
  const normalized = normalizarTexto(risk).toUpperCase();
  if (normalized === "LOW" || normalized === "BAIXO") return [22, 163, 74];
  if (normalized === "MEDIUM" || normalized === "MEDIO") return [217, 119, 6];
  return [220, 38, 38];
}

async function generateAuditPdfReport() {
  const entry = currentAuditEntry || getAuditHistory()[0];
  if (!entry) {
    if (elements.jsonResult) {
      elements.jsonResult.textContent = "Faça uma auditoria antes de gerar o PDF.";
    }
    return;
  }

  const analiseId = pickValue(entry.details || {}, ["id", "Id"], null);
  if (analiseId) {
    try {
      const controllerPdf = new AbortController();
      const timeoutPdf = setTimeout(() => controllerPdf.abort(), REQUEST_TIMEOUTS_MS.pdf);
      let respPdf;
      try {
        respPdf = await fetch(AUDIT_ENDPOINTS.pdf(analiseId), {
          headers: { "Accept": "application/pdf" },
          signal: controllerPdf.signal
        });
      } finally {
        clearTimeout(timeoutPdf);
      }

      const tipo = respPdf.headers.get("content-type") || "";
      if (respPdf.ok && tipo.includes("application/pdf")) {
        const blob = await respPdf.blob();
        const cabecalho = await blob.slice(0, 5).text();
        if (blob.size > 0 && cabecalho === "%PDF-") {
          const urlPdf = URL.createObjectURL(blob);
          const link = document.createElement("a");
          link.href = urlPdf;
          link.download = `cybercheck-${analiseId}.pdf`;
          link.click();
          setTimeout(() => URL.revokeObjectURL(urlPdf), 1000);
          return;
        }
      }
    } catch (error) {
      console.warn("[CyberCheck] PDF back-end indisponível, usando local:", error?.message || error);
    }
  }

  const jspdfLib = window.jspdf;
  if (!jspdfLib?.jsPDF) {
    if (elements.jsonResult) {
      elements.jsonResult.textContent = "Erro: biblioteca jsPDF não carregada.";
    }
    return;
  }

  const { jsPDF } = jspdfLib;
  const doc = new jsPDF({ orientation: "portrait", unit: "mm", format: "a4" });
  const achados = (entry.resultados || []).map(explicarAchado);
  const falhas = achados.filter((item) => item.passou === false)
    .sort((a, b) => b.impacto - a.impacto);
  const aprovados = achados.filter((item) => item.passou === true).length;
  const naoVerificados = achados.filter((item) => item.passou === null).length;
  const cor = paletteForRisk(entry.risk);
  let y = 18;

  const novaPaginaSePrecisar = (altura = 12) => {
    if (y + altura > 280) {
      doc.addPage();
      y = 18;
    }
  };
  const titulo = (texto) => {
    novaPaginaSePrecisar(24);
    doc.setFontSize(15);
    doc.setTextColor(15, 23, 42);
    doc.text(texto, 14, y);
    y += 8;
  };
  const paragrafo = (texto, tamanho = 10) => {
    doc.setFontSize(tamanho);
    doc.setTextColor(51, 65, 85);
    const linhas = doc.splitTextToSize(String(texto), 182);
    for (const linha of linhas) {
      novaPaginaSePrecisar(6);
      doc.text(linha, 14, y);
      y += 5;
    }
    y += 3;
  };

  doc.setFillColor(15, 23, 42);
  doc.rect(0, 0, 210, 42, "F");
  doc.setTextColor(255, 255, 255);
  doc.setFontSize(22);
  doc.text("CyberCheck PRO", 14, 18);
  doc.setFontSize(12);
  doc.text("Relatório técnico de auditoria de segurança", 14, 27);
  doc.setFontSize(10);
  doc.text(`Alvo: ${entry.target}`, 14, 35);
  y = 52;

  titulo("Resumo executivo");
  paragrafo(
    `Nota de segurança ${entry.score}/100 (${entry.grade}), risco ${entry.risk}. ` +
    `${aprovados} verificações aprovadas, ${falhas.length} falhas e ${naoVerificados} não verificadas. ` +
    `Tempo de análise ${formatElapsedSeconds(entry.elapsedMs)}. ` +
    "Use o plano de ação abaixo para corrigir primeiro o que tem maior impacto."
  );
  paragrafo(`ID da auditoria: ${entry.id}`);
  paragrafo(`Data: ${new Date(entry.timestamp).toLocaleString("pt-BR")}`);

  doc.setFillColor(cor[0], cor[1], cor[2]);
  doc.roundedRect(14, y, 182, 16, 3, 3, "F");
  doc.setTextColor(255, 255, 255);
  doc.setFontSize(14);
  doc.text(`Segurança ${entry.score}/100  |  Risco ${entry.risk}`, 20, y + 10);
  y += 24;

  titulo("Verificações realizadas");
  if (typeof doc.autoTable === "function") {
    doc.autoTable({
      startY: y,
      head: [["Categoria", "Resultado", "Impacto", "Evidência"]],
      body: achados.map((item) => [
        item.categoria,
        item.passou === null ? "NÃO VERIFICADO" : item.passou ? "OK" : "FALHA",
        String(item.impacto),
        item.detalhe
      ]),
      styles: { fontSize: 8, cellPadding: 2 },
      headStyles: { fillColor: [15, 23, 42] }
    });
    y = doc.lastAutoTable.finalY + 10;
  } else {
    achados.forEach((item) => {
      paragrafo(
        `${item.passou === null ? "NÃO VERIFICADO" : item.passou ? "OK" : "FALHA"} - ${item.categoria} ` +
        `(impacto ${item.impacto}): ${item.detalhe}`,
        9
      );
    });
  }

  titulo("Plano de ação priorizado");
  if (falhas.length === 0) {
    paragrafo("Nenhuma falha encontrada nas verificações executadas. Continue monitorando.");
  } else {
    falhas.forEach((item, index) => {
      titulo(`${index + 1}. ${item.categoria} - prioridade ${item.prioridade}`);
      paragrafo(`Evidência: ${item.detalhe}`);
      paragrafo(`Risco: ${item.risco}`);
      paragrafo(`Como corrigir: ${item.correcao}`);
      paragrafo(`Impacto na nota de risco: ${item.impacto} pontos.`);
    });
  }

  titulo("Metodologia e referências");
  paragrafo(
    "Metodologia: requisição real ao alvo, verificação de HTTPS/certificado, DNS/SPF/DMARC, " +
    "cabeçalhos, cookies, redirecionamentos, status HTTP e reputação quando configurada. " +
    "Referências de boas práticas: OWASP Top 10, OWASP ASVS, NIST Cybersecurity Framework e CIS Controls."
  );

  titulo("Limites desta auditoria");
  paragrafo(
    "Este relatório mostra somente verificações realmente executadas pelo CyberCheck PRO. " +
    "Item não verificado não deve ser tratado como seguro. Repita a auditoria após corrigir."
  );

  const totalPaginas = doc.getNumberOfPages();
  for (let pagina = 1; pagina <= totalPaginas; pagina++) {
    doc.setPage(pagina);
    doc.setFontSize(8);
    doc.setTextColor(100, 116, 139);
    doc.text(
      `CyberCheck PRO | Auditoria ${entry.id} | Página ${pagina}/${totalPaginas}`,
      14,
      292
    );
  }

  doc.save(`cybercheck-${entry.id}.pdf`);
}

// ==========================================
// Inicialização e eventos
// ==========================================

function initAuditModule() {
  const savedTheme = localStorage.getItem(THEME_STORAGE_KEY) || "dark";
  applyAuditTheme(savedTheme);

  if (elements.auditForm) {
    elements.auditForm.addEventListener("submit", handleRunAudit);
  } else {
    elements.runAuditBtn?.addEventListener("click", handleRunAudit);
  }
  elements.exportPdfBtn?.addEventListener("click", generateAuditPdfReport);
  elements.themeToggleBtn?.addEventListener("click", toggleAuditTheme);
  document.getElementById("copyJsonBtn")?.addEventListener("click", async () => {
    await navigator.clipboard?.writeText(elements.jsonResult?.textContent || "{}");
  });
  document.getElementById("downloadJsonBtn")?.addEventListener("click", () => {
    const blob = new Blob([elements.jsonResult?.textContent || "{}"], { type: "application/json" });
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = "cybercheck-auditoria.json";
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  });

  elements.quickUrlButtons.forEach((button) => {
    button.addEventListener("click", () => {
      const url = button.dataset.url || button.textContent.trim();
      if (elements.targetInput) elements.targetInput.value = url;
      handleRunAudit();
    });
  });

  syncChannel?.addEventListener("message", () => {
    renderHistory(getAuditHistory());
  });

  const history = getAuditHistory();
  renderHistory(history);
  if (history[0]) renderAuditResult(history[0]);

  checkApiHealth();
  carregarHistoricoServidor();
}

document.addEventListener("DOMContentLoaded", initAuditModule);
