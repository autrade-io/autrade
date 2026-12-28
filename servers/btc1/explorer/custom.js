// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
$(document).ready(function() {
  /* Add custom javascript code here */

  // AuTrade: never show DataTables error popups to visitors. If a table's
  // data request fails (for example while the explorer restarts), the table
  // keeps its last rows and fills again on its next refresh.
  if ($.fn.dataTable) $.fn.dataTable.ext.errMode = 'none';
});
