// 一页里中英文都写着，这里只留一种：地址后面带 #zh、#en 的照它来，没带的跟着浏览器的语言。
// 没有脚本的时候两种都看得到。
(function () {
  var root = document.documentElement;
  function named() {
    var h = location.hash.replace('#', '');
    return h === 'zh' || h === 'en' ? h : null;
  }
  var chosen = named();
  var lang = chosen || (/^zh/i.test(navigator.language || '') ? 'zh' : 'en');
  var button = null;

  function apply() {
    root.setAttribute('data-lang', lang);
    root.lang = lang === 'zh' ? 'zh-Hans' : 'en';
    if (button) button.textContent = lang === 'zh' ? 'English' : '中文';
    // 自己挑过语言的，点到别的页还是这一种
    var links = document.querySelectorAll('a[data-keep]');
    for (var i = 0; i < links.length; i++) links[i].hash = chosen || '';
  }
  apply();

  document.addEventListener('DOMContentLoaded', function () {
    var nav = document.querySelector('.top nav');
    if (nav) {
      button = document.createElement('button');
      button.type = 'button';
      button.className = 'lang';
      button.addEventListener('click', function () {
        lang = lang === 'zh' ? 'en' : 'zh';
        chosen = lang;
        history.replaceState(null, '', '#' + lang);
        apply();
      });
      nav.appendChild(button);
    }
    apply();
  });
  window.addEventListener('hashchange', function () {
    var h = named();
    if (h) { chosen = h; lang = h; apply(); }
  });
})();
