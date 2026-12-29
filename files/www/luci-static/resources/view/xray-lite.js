'use strict';
'require view';
'require rpc';
'require poll';
'require ui';

const getStatus = rpc.declare({ object: 'xray-lite', method: 'status' });
const save = rpc.declare({ object: 'xray-lite', method: 'save', params: [ 'link' ] });
const getApplyStatus = rpc.declare({ object: 'xray-lite', method: 'apply_status' });
const disable = rpc.declare({ object: 'xray-lite', method: 'disable' });

async function saveAndWait(link) {
	const request = await save(link);
	if (!request.ok)
		return request;

	const deadline = Date.now() + 150000;
	while (Date.now() < deadline) {
		await new Promise(resolve => setTimeout(resolve, 2000));
		const result = await getApplyStatus();
		if (result.job !== request.job)
			throw new Error('عملیات دیگری جایگزین این درخواست شد.');
		if (!result.pending)
			return result;
	}
	throw new Error('نتیجهٔ راه‌اندازی هنوز آماده نیست. وضعیت سرویس را بررسی کنید.');
}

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
		const status = E('p', { class: 'xray-lite-status', role: 'status' });
		let busy = false;

		const renderStatus = function(state) {
			const service = state.running ? 'سرویس فعال است' :
				state.enabled ? 'سرویس در حال اجرا نیست' : 'سرویس خاموش است';
			const memory = (state.available_kb / 1024).toFixed(1);
			status.dataset.state = state.running ? 'running' : 'idle';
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
			status.dataset.state = 'busy';
			status.textContent = 'در حال اعمال تنظیمات… اولین راه‌اندازی ممکن است کمی طول بکشد.';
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
					const result = await saveAndWait(link.value.trim());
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
		return E('section', { class: 'xray-lite-panel', lang: 'fa', dir: 'rtl' }, [
			E('link', { rel: 'stylesheet', href: L.resource('xray-lite/panel.css') }),
			E('h2', {}, 'تنظیمات Xray Lite'),
			status,
			E('label', { for: 'xray-lite-link' }, 'لینک VLESS + TLS'),
			E('p', { class: 'xray-lite-help' }, 'برای RAW، WebSocket یا XHTTP'),
			link,
			E('div', { class: 'xray-lite-actions' }, [ enableButton, disableButton ])
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});
