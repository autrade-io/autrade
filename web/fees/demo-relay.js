// Demo relay for the fees page. It runs only in this page, sends no request,
// and returns a fixed example. It is NOT the real balance relay.
(function () {
  var MIN_AU = 0.001;
  function demoRelay(auBalance) {
    var now = Math.floor(Date.now() / 1000);
    var holds = auBalance >= MIN_AU;
    // Same shape as a real attestation (see #attestation), with made-up values.
    return {
      v: 1,
      kid: 'demo-0',
      takerKey: '03' + '00'.repeat(32),
      auRef: 'demo-' + (holds ? 'holder' : 'none'),
      eligible: holds,
      issuedAt: now,
      expiresAt: now + 600,
      sig: 'DEMO-NOT-A-SIGNATURE'
    };
  }
  function show(att) {
    var status = document.getElementById('status');
    if (att.eligible) {
      status.className = 'card member';
      status.innerHTML = '<strong>AU holder</strong>: you have the 0.05% rate (demo). ' +
        'In this demo the attestation lasts 10 minutes; the real duration is not set yet.';
    } else {
      status.className = 'card';
      status.textContent = 'Standard rate: 0.10% (demo). Hold at least 0.001 AU to get 0.05%.';
    }
    document.getElementById('attestation').textContent = JSON.stringify(att, null, 2);
  }
  var buttons = document.querySelectorAll('#demo button[data-au]');
  for (var i = 0; i < buttons.length; i++) {
    buttons[i].addEventListener('click', function (e) {
      show(demoRelay(parseFloat(e.currentTarget.getAttribute('data-au'))));
    });
  }
})();
