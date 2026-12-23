/* CyberCheck PRO - Histórico conectado à API real (Render + Neon) */
"use strict";
const API_BASE_URL = "https://aws-security-analyzer.onrender.com";
const HISTORY_STORAGE_KEY = "cybershield_audit_history_v1";
const THEME_STORAGE_KEY = "cybershield_theme";
const TIMEOUT_MS = 30000;
const state = { allEntries: [], filteredEntries: [], loading: false };
const dom = {};
["themeToggle","history-theme-css","historySearchInput","historyRiskFilter","clearHistoryBtn","exportHistoryJsonBtn","historyFilteredCount","historyAverageScore","historyHighCount","historyLowCount","historyList"].forEach(id=>{dom[id]=document.getElementById(id);});

function clamp(n){n=Number(n);return Number.isFinite(n)?Math.max(0,Math.min(100,Math.round(n))):0;}
function scoreOf(e){return clamp(100-Number(e&&e.notaRisco||0));}
function gradeOf(s){return s>=90?"A":s>=80?"B":s>=65?"C":s>=50?"D":"F";}
function riskKey(e){const r=String(e&&e.nivelRisco||"").normalize("NFD").replace(/[\u0300-\u036f]/g,"").toLowerCase();if(r.includes("alto")||r.includes("crit"))return"HIGH";if(r.includes("medio"))return"MEDIUM";if(r.includes("baixo"))return"LOW";const s=scoreOf(e);return s>=85?"LOW":s>=60?"MEDIUM":"HIGH";}
function riskLabel(k){return k==="HIGH"?"Alto":k==="MEDIUM"?"Médio":"Baixo";}
function fmtDate(v){const d=new Date(v);return Number.isNaN(d.getTime())?"Data não informada":d.toLocaleString("pt-BR");}
async function fetchTimeout(url,opts={}){const c=new AbortController();const t=setTimeout(()=>c.abort(),TIMEOUT_MS);try{return await fetch(url,{...opts,signal:c.signal});}finally{clearTimeout(t);}}
async function fetchJson(path){const r=await fetchTimeout(API_BASE_URL+path,{headers:{Accept:"application/json"}});const text=await r.text();let data=null;try{data=text?JSON.parse(text):null;}catch(_){}if(!r.ok)throw new Error("API respondeu HTTP "+r.status+(text?": "+text.slice(0,160):""));return data;}

function applyTheme(theme){const t=theme==="light"?"light":"dark";document.documentElement.setAttribute("data-theme",t);document.body.dataset.theme=t;document.body.setAttribute("data-theme",t);const link=dom["history-theme-css"];if(link)link.href="../styles-"+t+"/dashboard.css";try{localStorage.setItem(THEME_STORAGE_KEY,t);}catch(_){}}
function toggleTheme(){applyTheme(document.body.dataset.theme==="light"?"dark":"light");}

function getFiltered(){const term=(dom.historySearchInput?.value||"").trim().toLowerCase();const risk=(dom.historyRiskFilter?.value||"ALL").toUpperCase();return state.allEntries.filter(e=>(risk==="ALL"||riskKey(e)===risk)&&(!term||String(e.url||"").toLowerCase().includes(term)));}
function updateKpis(list){if(dom.historyFilteredCount)dom.historyFilteredCount.textContent=String(list.length);if(dom.historyAverageScore)dom.historyAverageScore.textContent=list.length?(list.reduce((a,e)=>a+scoreOf(e),0)/list.length).toFixed(1):"--";if(dom.historyHighCount)dom.historyHighCount.textContent=String(list.filter(e=>riskKey(e)==="HIGH").length);if(dom.historyLowCount)dom.historyLowCount.textContent=String(list.filter(e=>riskKey(e)==="LOW").length);}

async function downloadPdf(id,btn){btn.disabled=true;try{const r=await fetchTimeout(API_BASE_URL+"/api/v1/Analises/"+encodeURIComponent(id)+"/pdf");if(!r.ok)throw new Error("HTTP "+r.status);const blob=await r.blob();if(!blob.size||(await blob.slice(0,5).text())!=="%PDF-")throw new Error("Arquivo recebido não é um PDF válido.");const url=URL.createObjectURL(blob);const a=document.createElement("a");a.href=url;a.download="cybercheck-relatorio.pdf";document.body.appendChild(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),1000);}catch(e){alert("Não foi possível baixar o PDF: "+(e.name==="AbortError"?"tempo esgotado":e.message));}finally{btn.disabled=false;}}

function buildItem(item){const li=document.createElement("li");li.className="history-item";
 const title=document.createElement("div");const strong=document.createElement("strong");strong.textContent=item.url+" — Score "+scoreOf(item)+"/100 ("+gradeOf(scoreOf(item))+") — Risco "+(item.nivelRisco||riskLabel(riskKey(item)));title.appendChild(strong);li.appendChild(title);
 const meta=document.createElement("div");meta.textContent=fmtDate(item.dataCriacao)+" — HTTP "+(item.statusCodeHttp??"Não verificado")+" — "+(item.tempoRespostaMs??"--")+" ms";li.appendChild(meta);
 const detail=document.createElement("div");detail.hidden=true;li.appendChild(detail);
 const actions=document.createElement("div");
 const btnDetail=document.createElement("button");btnDetail.type="button";btnDetail.textContent="Ver detalhes";
 btnDetail.addEventListener("click",async()=>{if(!detail.hidden){detail.hidden=true;btnDetail.textContent="Ver detalhes";return;}btnDetail.disabled=true;detail.hidden=false;detail.textContent="Carregando detalhes do servidor...";try{const d=await fetchJson("/api/v1/Analises/"+encodeURIComponent(item.id));const res=Array.isArray(d.resultados)?d.resultados:[];detail.innerHTML="";if(!res.length){detail.textContent="Categorias: Não verificado nesta auditoria.";}else{const ul=document.createElement("ul");res.forEach(r=>{const x=document.createElement("li");x.textContent=r.categoria+": "+(r.passou?"Aprovado":"Atenção")+" (impacto "+(Number(r.impactoNota)||0)+") — "+(r.detalhe||"Sem detalhe informado.");ul.appendChild(x);});detail.appendChild(ul);}btnDetail.textContent="Ocultar detalhes";}catch(e){detail.textContent="Erro ao carregar detalhes: "+(e.name==="AbortError"?"tempo esgotado":e.message);}finally{btnDetail.disabled=false;}});
 const btnPdf=document.createElement("button");btnPdf.type="button";btnPdf.textContent="Baixar PDF";btnPdf.addEventListener("click",()=>downloadPdf(item.id,btnPdf));
 const linkReport=document.createElement("a");linkReport.href="../reports/reports.html?id="+encodeURIComponent(item.id);linkReport.textContent="Abrir em Relatórios";linkReport.className="quick-url-btn";
 const linkAudit=document.createElement("a");linkAudit.href="../audit/audit.html?target="+encodeURIComponent(item.url);linkAudit.textContent="Auditar de novo";linkAudit.className="quick-url-btn";
 actions.append(btnDetail,btnPdf,linkReport,linkAudit);li.appendChild(actions);return li;}

function render(){state.filteredEntries=getFiltered();updateKpis(state.filteredEntries);const ul=dom.historyList;if(!ul)return;ul.innerHTML="";if(!state.filteredEntries.length){ul.innerHTML='<li class="history-empty">Nenhuma auditoria encontrada. Faça uma auditoria ou ajuste o filtro.</li>';return;}const frag=document.createDocumentFragment();state.filteredEntries.forEach(e=>frag.appendChild(buildItem(e)));ul.appendChild(frag);}
function showMessage(msg){if(dom.historyList)dom.historyList.innerHTML="";const li=document.createElement("li");li.className="history-empty";li.textContent=msg;if(dom.historyList)dom.historyList.appendChild(li);}

async function load(){if(state.loading)return;state.loading=true;showMessage("Carregando histórico do servidor... (se o Render estiver acordando, pode demorar)");try{await fetchJson("/health").catch(()=>null);const data=await fetchJson("/api/v1/Analises?limite=50");state.allEntries=(Array.isArray(data)?data:[]).sort((a,b)=>new Date(b.dataCriacao)-new Date(a.dataCriacao));render();}catch(e){state.allEntries=[];updateKpis([]);showMessage("Erro ao carregar histórico do servidor: "+(e.name==="AbortError"?"tempo esgotado, recarregue a página":e.message));}finally{state.loading=false;}}

function exportJson(){const payload=JSON.stringify(state.filteredEntries,null,2);const blob=new Blob([payload],{type:"application/json"});const url=URL.createObjectURL(blob);const a=document.createElement("a");a.href=url;a.download="cybercheck-historico-"+new Date().toISOString().slice(0,10)+".json";document.body.appendChild(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),1000);}
function clearLocal(){try{localStorage.removeItem(HISTORY_STORAGE_KEY);}catch(_){}alert("Cópia local limpa. O histórico do servidor (Neon) não é apagado por esta página, porque a API não tem rota de exclusão; ao recarregar, ele volta a aparecer.");load();}

document.addEventListener("DOMContentLoaded",()=>{let theme="dark";try{theme=localStorage.getItem(THEME_STORAGE_KEY)||"dark";}catch(_){}applyTheme(theme);
 if(dom.themeToggle)dom.themeToggle.addEventListener("click",toggleTheme);
 if(dom.historySearchInput)dom.historySearchInput.addEventListener("input",render);
 if(dom.historyRiskFilter)dom.historyRiskFilter.addEventListener("change",render);
 if(dom.clearHistoryBtn)dom.clearHistoryBtn.addEventListener("click",clearLocal);
 if(dom.exportHistoryJsonBtn)dom.exportHistoryJsonBtn.addEventListener("click",exportJson);
 load();});
