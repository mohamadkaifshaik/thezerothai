// Help: search and topics. Without this file every answer is simply listed.
(function () {
  'use strict';
  var input = document.getElementById('help-search');
  var chips = document.querySelectorAll('.chip[data-show]');
  var topics = document.querySelectorAll('[data-topic]');
  var none = document.getElementById('help-none');
  var count = document.getElementById('help-count');
  var topic = '';

  function show() {
    var words = input.value.toLowerCase().split(/\s+/).filter(Boolean);
    var shown = 0;
    topics.forEach(function (t) {
      var inTopic = 0;
      var heading = t.querySelector('h2').textContent + ' ';
      t.querySelectorAll('.qa').forEach(function (qa) {
        var text = (heading + qa.textContent).toLowerCase();
        var fits = (!topic || t.id === topic) && words.every(function (w) { return text.indexOf(w) !== -1; });
        qa.hidden = !fits;
        if (fits) inTopic += 1;
      });
      t.hidden = inTopic === 0;
      shown += inTopic;
    });
    none.hidden = shown > 0;
    count.textContent = shown === 1 ? '1 answer' : shown + ' answers';
  }
  input.addEventListener('input', show);
  chips.forEach(function (c) {
    c.addEventListener('click', function () {
      chips.forEach(function (x) { x.setAttribute('aria-pressed', String(x === c)); });
      topic = c.getAttribute('data-show');
      show();
    });
  });
})();
