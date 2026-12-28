'use strict';
'require baseclass';

return baseclass.extend({
	title: _('Xray Lite'),

	render: function() {
		return E('a', { 'href': L.url('admin/services/xray-lite') }, _('Open Xray Lite settings'));
	}
});
