var G = function() { return window.go.main.App; };

var $dot = document.getElementById('status-indicator');
var $text = document.getElementById('status-text');
var $timer = document.getElementById('timer');
var $path = document.getElementById('output-path');
var $btnStart = document.getElementById('btn-start');
var $btnStop = document.getElementById('btn-stop');
var $btnOpen = document.getElementById('btn-open-folder');
var $btnGrant = document.getElementById('btn-grant');
var $banner = document.getElementById('perm-banner');
var $recent = document.getElementById('recent-list');
var $permTxt = document.getElementById('perm-text');

var curPath = '', timerH = null, t0 = 0, history = [];

function fmt(s){var h=String(Math.floor(s/3600)).padStart(2,'0'),m=String(Math.floor(s%3600/60)).padStart(2,'0'),c=String(Math.floor(s%60)).padStart(2,'0');return h+':'+m+':'+c}
function startTimer(){t0=Date.now();timerH=setInterval(function(){$timer.textContent=fmt((Date.now()-t0)/1000)},200)}
function stopTimer(){if(timerH){clearInterval(timerH);timerH=null}}

function setReady() {
    stopTimer();
    $dot.className = 'status-dot status-dot--done';
    $text.textContent = '就绪';
    $btnStart.disabled = false;
    $btnStop.disabled = true;
}

// Promise with timeout
function withTimeout(p, ms) {
    return new Promise(function(resolve) {
        var done = false;
        p.then(function(v) { if(!done){done=true;resolve(v);} });
        setTimeout(function() { if(!done){done=true;resolve({ok:false,error:'timeout'});} }, ms);
    });
}

$btnStart.addEventListener('click', async function() {
    $btnStart.disabled = true;
    $text.textContent = '准备中...';
    $banner.style.display = 'none';
    try {
        var r = await withTimeout(G().StartRecording(), 10000);
        if (r && r.ok) {
            curPath = r.path;
            $dot.className = 'status-dot status-dot--rec';
            $text.textContent = '录制中...';
            $btnStop.disabled = false;
            $path.textContent = r.path;
            startTimer();
        } else {
            setReady();
            if (r && r.error && (r.error.indexOf('权限')>=0 || r.error.indexOf('TCC')>=0)) {
                $banner.style.display = 'flex';
                $permTxt.textContent = r.error;
            }
        }
    } catch(e) { setReady(); }
});

$btnStop.addEventListener('click', async function() {
    if ($btnStop.disabled) return;
    $btnStop.disabled = true;
    $text.textContent = '停止中...';
    var savedPath = curPath;
    var savedDur = $timer.textContent;
    curPath = '';
    try {
        await withTimeout(G().StopRecording(), 5000);
    } catch(e) {}
    // ALWAYS restore UI
    if (savedPath) {
        history.unshift({name: savedPath.split('/').pop(), path: savedPath, dur: savedDur});
        renderRecent();
    }
    setReady();
});

$btnOpen.addEventListener('click', async function() {
    try { var d = await G().GetOutputDir(); if(d) G().OpenFolder(d); } catch(e){}
});

$btnGrant.addEventListener('click', async function() {
    try { var ok = await G().RequestPermission(); $banner.style.display = ok?'none':'flex'; } catch(e){}
});

function renderRecent() {
    if(!history.length){$recent.innerHTML='<p class="recent__empty">暂无录制记录</p>';return;}
    $recent.innerHTML = history.map(function(r){
        return '<div class="recent__item" data-p="'+r.path+'"><span class="recent__name">📄 '+r.name+'</span><span class="recent__dur">'+r.dur+'</span></div>';
    }).join('');
    $recent.querySelectorAll('.recent__item').forEach(function(el){
        el.addEventListener('click',function(){G().OpenFolder(el.dataset.p)});
    });
}

(async function(){
    await new Promise(function(r){setTimeout(r,500)});
    try{var s=await G().Status();$banner.style.display=s.hasPermission?'none':'flex';$path.textContent=s.outputDir||'—'}catch(e){}
    renderRecent();
})();
