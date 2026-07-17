'use strict';
'require baseclass';

return baseclass.extend({
	title: _('Xray Lite'),

	render: function() {
		return E('div', {
			'class': 'alert-message info',
			'style': 'line-height:1.8'
		}, [
			E('div', { 'dir': 'rtl', 'style': 'text-align:right' }, [
				'برای واردکردن کانفیگ VLESS + TLS و مدیریت اتصال Xray، صفحهٔ ',
				E('a', { 'href': '/xray-lite/' }, [ '/xray-lite/' ]),
				' را باز کنید. '
			]),
			E('div', { 'dir': 'ltr', 'style': 'text-align:left;margin-top:.5em' }, [
				'To configure VLESS + TLS and manage Xray, open ',
				E('a', { 'href': '/xray-lite/' }, [ '/xray-lite/' ]),
				'.'
			])
		]);
	}
});
