/* CyberCheck PRO - Relatórios conectados à API real (Render + Neon) */
"use strict";
const API_BASE_URL = "https://aws-security-analyzer.onrender.com";
const THEME_STORAGE_KEY = "cybershield_theme";
const TIMEOUT_MS = 30000;
const EXPECTED_MODULES = ["HTTPS","Certificado SSL","Headers","DNS","SPF","DMARC","Cookies","Redirecionamentos","Reputação","Status HTTP"];
const state = { entries: [], selected: null, loading: false };
const dom = {};
["themeToggle","reports-theme-css","reports-page-css","reportAuditSelect","exportSingleJsonBtn","exportAllJsonBtn","exportReportPdfBtn","reportTarget","reportScore","reportGrade","reportRisk","reportModulesList","reportRecommendationsList","reportJsonPreview"].forEach(id=>{dom[id]=document.getElementById(id);});

function clamp(n){n=Number(n);return Number.isFinite(n)?Math.max(0,Math.min(100,Math.round(n))):0;}
function scoreOf(e){return clamp(100-Number(e&&e.notaRisco||0));}
function gradeOf(s){return s>=90?"A":s>=80?"B":s>=65?"C":s>=50?"D":"F";}
function riskKey(e){const r=String(e&&e.nivelRisco||"").normalize("NFD").replace(/[\u0300-\u036f]/g,"").toLowerCase();if(r.includes("alto")||r.includes("crit"))return"HIGH";if(r.includes("medio"))return"MEDIUM";if(r.includes("baixo"))return"LOW";const s=scoreOf(e);return s>=85?"LOW":s>=60?"MEDIUM":"HIGH";}
function riskLabel(k){return k==="HIGH"?"Alto":k==="MEDIUM"?"Médio":"Baixo";}
function fmtDate(v){const d=new Date(v);return Number.isNaN(d.getTime())?"Data não informada":d.toLocaleString("pt-BR");}
function norm(s){return String(s||"").normalize("NFD").replace(/[\u0300-\u036f]/g,"").toLowerCase();}
async function fetchTimeout(url,opts={}){const c=new AbortController();const t=setTimeout(()=>c.abort(),TIMEOUT_MS);try{return await fetch(url,{...opts,signal:c.signal});}finally{clearTimeout(t);}}
async function fetchJson(path){const r=await fetchTimeout(API_BASE_URL+path,{headers:{Accept:"application/json"}});const text=await r.text();let data=null;try{data=text?JSON.parse(text):null;}catch(_){}if(!r.ok)throw new Error("API respondeu HTTP "+r.status+(text?": "+text.slice(0,160):""));return data;}
function setText(id,text){if(dom[id])dom[id].textContent=text;}

function applyTheme(theme){const t=theme==="light"?"light":"dark";document.documentElement.setAttribute("data-theme",t);document.body.dataset.theme=t;document.body.setAttribute("data-theme",t);if(dom["reports-theme-css"])dom["reports-theme-css"].href="../styles-"+t+"/dashboard.css";if(dom["reports-page-css"])dom["reports-page-css"].href="../styles-"+t+"/reports.css";try{localStorage.setItem(THEME_STORAGE_KEY,t);}catch(_){}}
function toggleTheme(){applyTheme(document.body.dataset.theme==="light"?"dark":"light");}

function recommendationFor(r){const c=norm(r.categoria);const impact=Number(r.impactoNota)||0;const priority=impact>=20?"Alta":impact>=10?"Média":"Baixa";
 if(c.includes("https")&&!c.includes("certificado"))return"["+priority+"] Ativar HTTPS em todo o site e redirecionar HTTP para HTTPS.";
 if(c.includes("certificado")||c.includes("ssl")||c.includes("tls"))return"["+priority+"] Renovar/corrigir o certificado SSL/TLS e validar cadeia e data de validade.";
 if(c.includes("header")||c.includes("cabecalho"))return"["+priority+"] Configurar os headers de segurança que faltam (HSTS, CSP, X-Frame-Options, X-Content-Type-Options, Referrer-Policy).";
 if(c.includes("spf"))return"["+priority+"] Publicar/corrigir o registro SPF no DNS para reduzir falsificação de e-mail.";
 if(c.includes("dmarc"))return"["+priority+"] Publicar registro DMARC no DNS e acompanhar os relatórios.";
 if(c.includes("dns"))return"["+priority+"] Revisar os registros DNS do domínio.";
 if(c.includes("cookie"))return"["+priority+"] Marcar cookies com Secure, HttpOnly e SameSite quando aplicável.";
 if(c.includes("redirecion"))return"["+priority+"] Reduzir/corrigir redirecionamentos, garantindo destino final em HTTPS.";
 if(c.includes("reputa")||c.includes("virustotal"))return"["+priority+"] Investigar a reputação do domínio e remover conteúdo/URLs sinalizados.";
 if(c.includes("status"))return"["+priority+"] Corrigir o status HTTP retornado pela página inicial.";
 return"["+priority+"] Corrigir a categoria "+r.categoria+" conforme o detalhe da auditoria e auditar de novo para validar.";}

function renderSelected(){const e=state.selected;
 if(!e){setText("reportTarget","--");setText("reportScore","--");setText("reportGrade","--");setText("reportRisk","--");
  if(dom.reportModulesList)dom.reportModulesList.innerHTML='<li class="history-empty">Nenhuma auditoria selecionada.</li>';
  if(dom.reportRecommendationsList)dom.reportRecommendationsList.innerHTML='<li class="history-empty">Sem recomendações carregadas.</li>';
  setText("reportJsonPreview","{}");return;}
 const s=scoreOf(e);setText("reportTarget",e.url);setText("reportScore",s+"/100");setText("reportGrade",gradeOf(s));setText("reportRisk",(e.nivelRisco||riskLabel(riskKey(e)))+" — "+fmtDate(e.dataCriacao)+" — HTTP "+(e.statusCodeHttp??"Não verificado")+" — "+(e.tempoRespostaMs??"--")+" ms");
 const res=Array.isArray(e.resultados)?e.resultados:[];
 if(dom.reportModulesList){dom.reportModulesList.innerHTML="";const ul=dom.reportModulesList;
  res.forEach(r=>{const li=document.createElement("li");li.textContent=r.categoria+": "+(r.passou?"Aprovado":"Atenção")+" (impacto "+(Number(r.impactoNota)||0)+") — "+(r.detalhe||"Sem detalhe informado.");ul.appendChild(li);});
  EXPECTED_MODULES.forEach(m=>{if(!res.some(r=>norm(r.categoria).includes(norm(m))||norm(m).includes(norm(r.categoria)))){const li=document.createElement("li");li.textContent=m+": Não verificado";ul.appendChild(li);}});
  if(!ul.children.length)ul.innerHTML='<li class="history-empty">Não verificado.</li>';}
 if(dom.reportRecommendationsList){dom.reportRecommendationsList.innerHTML="";const falhas=res.filter(r=>r.passou===false).sort((a,b)=>(Number(b.impactoNota)||0)-(Number(a.impactoNota)||0));
  if(!res.length){dom.reportRecommendationsList.innerHTML='<li class="history-empty">Não verificado: sem categorias nesta auditoria.</li>';}
  else if(!falhas.length){dom.reportRecommendationsList.innerHTML='<li class="history-empty">Nenhuma falha nas categorias verificadas. Manter monitoramento e auditar periodicamente.</li>';}
  else falhas.forEach(r=>{const li=document.createElement("li");li.textContent=recommendationFor(r);dom.reportRecommendationsList.appendChild(li);});}
 setText("reportJsonPreview",JSON.stringify(e,null,2));}

async function selectEntry(id){if(!id){state.selected=null;renderSelected();return;}try{const d=await fetchJson("/api/v1/Analises/"+encodeURIComponent(id));state.selected=d;renderSelected();}catch(e){state.selected=state.entries.find(x=>String(x.id)===String(id))||null;renderSelected();alert("Detalhe completo não carregou ("+(e.name==="AbortError"?"tempo esgotado":e.message)+"). Mostrando os dados da lista.");}}
function fillSelect(){const sel=dom.reportAuditSelect;if(!sel)return;sel.innerHTML="";const first=document.createElement("option");first.value="";first.textContent=state.entries.length?"Selecione uma auditoria...":"Nenhuma auditoria no servidor";sel.appendChild(first);state.entries.forEach(e=>{const o=document.createElement("option");o.value=e.id;o.textContent=e.url+" — Score "+scoreOf(e)+"/100 — "+fmtDate(e.dataCriacao);sel.appendChild(o);});}
async function load(){if(state.loading)return;state.loading=true;try{await fetchJson("/health").catch(()=>null);const data=await fetchJson("/api/v1/Analises?limite=50");state.entries=(Array.isArray(data)?data:[]).sort((a,b)=>new Date(b.dataCriacao)-new Date(a.dataCriacao));fillSelect();const wanted=new URLSearchParams(location.search).get("id");const initial=state.entries.find(e=>String(e.id)===String(wanted))||state.entries[0];if(initial){if(dom.reportAuditSelect)dom.reportAuditSelect.value=initial.id;await selectEntry(initial.id);}else renderSelected();}
 catch(e){fillSelect();renderSelected();if(dom.reportModulesList)dom.reportModulesList.innerHTML="";const li=document.createElement("li");li.className="history-empty";li.textContent="Erro ao carregar relatórios do servidor: "+(e.name==="AbortError"?"tempo esgotado, recarregue a página":e.message);if(dom.reportModulesList)dom.reportModulesList.appendChild(li);}finally{state.loading=false;}}

function downloadJson(data,name){const blob=new Blob([JSON.stringify(data,null,2)],{type:"application/json"});const url=URL.createObjectURL(blob);const a=document.createElement("a");a.href=url;a.download=name;document.body.appendChild(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),1000);}
async function downloadPdf(){if(!state.selected){alert("Selecione uma auditoria primeiro.");return;}const btn=dom.exportReportPdfBtn;if(btn)btn.disabled=true;try{const r=await fetchTimeout(API_BASE_URL+"/api/v1/Analises/"+encodeURIComponent(state.selected.id)+"/pdf");if(!r.ok)throw new Error("HTTP "+r.status);const blob=await r.blob();if(!blob.size||(await blob.slice(0,5).text())!=="%PDF-")throw new Error("Arquivo recebido não é um PDF válido.");const url=URL.createObjectURL(blob);const a=document.createElement("a");a.href=url;a.download="cybercheck-relatorio.pdf";document.body.appendChild(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),1000);}catch(e){alert("Não foi possível baixar o PDF: "+(e.name==="AbortError"?"tempo esgotado":e.message));}finally{if(btn)btn.disabled=false;}}

document.addEventListener("DOMContentLoaded",()=>{let theme="dark";try{theme=localStorage.getItem(THEME_STORAGE_KEY)||"dark";}catch(_){}applyTheme(theme);
 if(dom.themeToggle)dom.themeToggle.addEventListener("click",toggleTheme);
 if(dom.reportAuditSelect)dom.reportAuditSelect.addEventListener("change",e=>selectEntry(e.target.value));
 if(dom.exportSingleJsonBtn)dom.exportSingleJsonBtn.addEventListener("click",()=>{if(!state.selected){alert("Selecione uma auditoria primeiro.");return;}downloadJson(state.selected,"cybercheck-relatorio.json");});
 if(dom.exportAllJsonBtn)dom.exportAllJsonBtn.addEventListener("click",()=>downloadJson(state.entries,"cybercheck-relatorios.json"));
 if(dom.exportReportPdfBtn)dom.exportReportPdfBtn.addEventListener("click",downloadPdf);
 load();});
