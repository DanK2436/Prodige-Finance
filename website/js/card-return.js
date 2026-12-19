(function () {
  var box = document.getElementById('cardReturnBox');
  if (!box) return;
  var ref = box.getAttribute('data-reference') || '';
  var target = box.getAttribute('data-target') || '/tarifs.html';
  // Origine du site qui a ouvert le paiement (vide = même origine que cette page).
  var openerOrigin = box.getAttribute('data-origin') || window.location.origin;
  try {
    if (window.opener && !window.opener.closed) {
      window.opener.postMessage({ type: 'PF_CARD_RETURN', reference: ref }, openerOrigin);
      window.close();
      return;
    }
  } catch (e) {
    // fallback redirect below
  }
  window.location.replace(target);
})();
