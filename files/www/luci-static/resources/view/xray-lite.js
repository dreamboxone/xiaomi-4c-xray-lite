'use strict';
'require view';
'require rpc';
'require poll';
'require ui';

const getStatus = rpc.declare({ object: 'xray-lite', method: 'status' });
const save = rpc.declare({ object: 'xray-lite', method: 'save', params: [ 'link' ] });
const disable = rpc.declare({ object: 'xray-lite', method: 'disable' });

return view.extend({
	load: function() {
		return getStatus();
	},

	render: function(initialStatus) {
		const link = E('textarea', {
			id: 'xray-lite-link',
			class: 'cbi-input-textarea',
			rows: 4,
			maxlength: 4096,
			dir: 'ltr',
			autocomplete: 'off',
			spellcheck: 'false',
			placeholder: 'vless://UUID@SERVER:443?security=tls&type=ws'
		});
		const status = E('p', { role: 'status' });
		let busy = false;

		const renderStatus = function(state) {
			const service = state.running ? 'سرویس فعال است' :
				state.enabled ? 'سرویس در حال اجرا نیست' : 'سرویس خاموش است';
			const memory = (state.available_kb / 1024).toFixed(1);
			status.textContent = service + ' · حافظهٔ در دسترس: ' + memory + ' MiB';
		};

		const refresh = async function() {
			if (!busy) {
				try {
					renderStatus(await getStatus());
				} catch (_) {
					status.textContent = 'خواندن وضعیت سرویس ممکن نشد.';
				}
			}
		};

		const submit = async function(operation) {
			busy = true;
			enableButton.disabled = disableButton.disabled = true;
			status.textContent = 'در حال اعمال تنظیمات…';
			try {
				const result = await operation();
				if (!result.ok)
					throw new Error(result.error);
			} catch (error) {
				ui.addNotification(null, E('p', {}, error.message));
			} finally {
				busy = false;
				enableButton.disabled = disableButton.disabled = false;
				await refresh();
			}
		};

		const enableButton = E('button', {
			type: 'button', class: 'btn cbi-button-positive',
			click: function() {
				if (!link.value.trim()) {
					link.focus();
					return;
				}
				return submit(async function() {
					const result = await save(link.value.trim());
					if (result.ok)
						link.value = '';
					return result;
				});
			}
		}, 'ذخیره و راه‌اندازی');
		const disableButton = E('button', {
			type: 'button', class: 'btn cbi-button-negative',
			click: function() { return submit(disable); }
		}, 'خاموش‌کردن');

		renderStatus(initialStatus);
		poll.add(refresh, 10);
		return E('div', { lang: 'fa', dir: 'rtl' }, [
			E('h2', {}, 'تنظیمات Xray Lite'),
			E('label', { for: 'xray-lite-link' }, 'لینک VLESS + TLS برای RAW، WebSocket یا XHTTP'),
			E('div', {}, link),
			E('div', { class: 'cbi-page-actions' }, [ enableButton, ' ', disableButton ]),
			status
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});
