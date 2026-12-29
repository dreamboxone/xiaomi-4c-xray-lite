'use strict';
'require view';
'require rpc';
'require poll';
'require ui';

const getStatus = rpc.declare({ object: 'xray-lite', method: 'status' });
const getProfiles = rpc.declare({ object: 'xray-lite', method: 'profiles' });
const save = rpc.declare({ object: 'xray-lite', method: 'save', params: [ 'link', 'name' ] });
const activate = rpc.declare({ object: 'xray-lite', method: 'activate', params: [ 'profile' ] });
const removeProfile = rpc.declare({ object: 'xray-lite', method: 'delete', params: [ 'profile' ] });
const getApplyStatus = rpc.declare({ object: 'xray-lite', method: 'apply_status' });
const disable = rpc.declare({ object: 'xray-lite', method: 'disable' });

async function applyAndWait(operation) {
	const request = await operation();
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
		return Promise.all([ getStatus(), getProfiles() ]);
	},

	render: function(initialData) {
		const initialStatus = initialData[0];
		const initialProfiles = initialData[1];
		const name = E('input', {
			id: 'xray-lite-name', class: 'cbi-input-text',
			maxlength: 80, placeholder: 'مثلاً اتصال خانه'
		});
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
		const profileSelect = E('select', { id: 'xray-lite-profile', class: 'cbi-input-select' });
		let busy = false;
		const renderProfiles = function(data) {
			profileSelect.replaceChildren();
			for (const profile of data.profiles || []) {
				const option = E('option', { value: profile.id }, profile.name + (profile.selected ? ' · انتخاب‌شده' : ''));
				option.selected = profile.selected;
				profileSelect.appendChild(option);
			}
			activateButton.disabled = removeButton.disabled = busy || !profileSelect.options.length;
		};

		const renderStatus = function(state) {
			const service = state.running ? 'سرویس فعال است' :
				state.enabled ? 'سرویس در حال اجرا نیست' : 'سرویس خاموش است';
			const memory = new Intl.NumberFormat('fa-IR', { minimumFractionDigits: 1, maximumFractionDigits: 1 }).format(state.available_kb * 1024 / 1000000);
			status.dataset.state = state.running ? 'running' : 'idle';
			status.textContent = service + ' · حافظه در دسترس: ' + memory + ' مگابایت';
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
			enableButton.disabled = disableButton.disabled = activateButton.disabled = removeButton.disabled = true;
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
				try { renderProfiles(await getProfiles()); } catch (_) { /* Status still refreshes below. */ }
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
					const result = await applyAndWait(() => save(link.value.trim(), name.value.trim()));
					if (result.ok) {
						link.value = '';
						name.value = '';
					}
					return result;
				});
			}
		}, 'ذخیره و راه‌اندازی');
		const disableButton = E('button', {
			type: 'button', class: 'btn cbi-button-negative',
			click: function() { return submit(disable); }
		}, 'خاموش‌کردن');
		const activateButton = E('button', {
			type: 'button', class: 'btn cbi-button-positive',
			click: function() { return submit(() => applyAndWait(() => activate(profileSelect.value))); }
		}, 'فعال‌کردن اتصال انتخابی');
		const removeButton = E('button', {
			type: 'button', class: 'btn cbi-button-negative',
			click: function() { return submit(() => removeProfile(profileSelect.value)); }
		}, 'حذف اتصال انتخابی');

		renderStatus(initialStatus);
		renderProfiles(initialProfiles);
		poll.add(refresh, 10);
		return E('section', { class: 'xray-lite-panel', lang: 'fa', dir: 'rtl' }, [
			E('link', { rel: 'stylesheet', href: L.resource('xray-lite/panel.css') }),
			E('h2', {}, 'تنظیمات Xray Lite'),
			status,
			E('label', { for: 'xray-lite-profile' }, 'کانفیگ ذخیره شده'),
			profileSelect,
			E('div', { class: 'xray-lite-actions' }, [ activateButton, removeButton ]),
			E('label', { for: 'xray-lite-name' }, 'نام کانفیگ جدید'),
			name,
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
