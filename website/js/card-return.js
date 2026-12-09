(function () {
  var box = document.getElementById('cardReturnBox');
  if (!box) return;
  var ref = box.getAttribute('data-reference') || '';
  var target = box.getAttribute('data-target') || '/tarifs.html';
  try {
    if (window.opener && !window.opener.closed) {
      window.opener.postMessage({ type: 'PF_CARD_RETURN', reference: ref }, window.location.origin);
      window.close();
      return;
    }
  } catch (e) {
    // fallback redirect below
  }
  window.location.replace(target);
})();
