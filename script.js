// ===== STATE =====
        let ACCOUNTS = [
            {
                id: 1001,
                name: 'Faizan Ali',
                pin: '1234',
                balance: 5000,
                dailyWithdrawn: 0,
                history: [],
                pinAttempts: 0
            }
        ];

        let nextAccountId = 1002;
        let currentAccount = null;
        let pinBuffer = '';
        let lockoutInterval = null;

        const CONFIG = {
            maxPinAttempts: 3,
            lockoutTime: 30,
            dailyLimit: 1000,
            maxHistory: 5,
            largeThreshold: 500
        };

        let pendingAction = null;
        let pendingAmount = 0;

        // ===== PARTICLES =====
        function createParticles() {
            const container = document.getElementById('particles');
            for (let i = 0; i < 30; i++) {
                const p = document.createElement('div');
                p.className = 'particle';
                p.style.left = Math.random() * 100 + '%';
                p.style.animationDelay = Math.random() * 15 + 's';
                p.style.animationDuration = (10 + Math.random() * 10) + 's';
                container.appendChild(p);
            }
        }
        createParticles();

        // ===== SCREEN MANAGEMENT =====
        function showScreen(screenId) {
            document.querySelectorAll('.screen').forEach(s => s.classList.remove('active'));
            document.getElementById(screenId).classList.add('active');

            if (screenId === 'screen-deposit' && currentAccount) {
                document.getElementById('deposit-balance').textContent = formatMoney(currentAccount.balance);
                document.getElementById('deposit-amount').value = '';
                document.getElementById('deposit-message').innerHTML = '';
            }
            if (screenId === 'screen-withdraw' && currentAccount) {
                document.getElementById('withdraw-balance').textContent = formatMoney(currentAccount.balance);
                document.getElementById('withdraw-amount').value = '';
                document.getElementById('withdraw-message').innerHTML = '';
                updateLimitBar();
            }
            if (screenId === 'screen-balance' && currentAccount) {
                document.getElementById('balance-amount').textContent = formatMoney(currentAccount.balance);
                document.getElementById('bal-info-name').textContent = currentAccount.name;
                document.getElementById('bal-info-number').textContent = '#' + currentAccount.id;
                updateBalanceLimitBar();
            }
            if (screenId === 'screen-info' && currentAccount) {
                document.getElementById('info-name').textContent = currentAccount.name;
                document.getElementById('info-number').textContent = '#' + currentAccount.id;
                document.getElementById('info-balance').textContent = '$' + formatMoney(currentAccount.balance);
            }
        }

        // ===== ACCOUNT SELECTION =====
        function renderAccounts() {
            const container = document.getElementById('accounts-list');
            if (ACCOUNTS.length === 0) {
                container.innerHTML = '<div class="message info"><span class="message-icon">&#9432;</span><span>No accounts found. Create one to get started.</span></div>';
                return;
            }

            let html = '<div class="account-grid">';
            ACCOUNTS.forEach(acc => {
                const initial = acc.name.charAt(0).toUpperCase();
                html += `
                    <div class="account-card" onclick="selectAccount(${acc.id})">
                        <div class="account-avatar">${initial}</div>
                        <div class="account-details">
                            <div class="account-name">${acc.name}</div>
                            <div class="account-number">Account #${acc.id}</div>
                        </div>
                        <div class="account-balance">$${formatMoney(acc.balance)}</div>
                    </div>`;
            });
            html += '</div>';
            container.innerHTML = html;
        }

        renderAccounts();

        function selectAccount(accountId) {
            currentAccount = ACCOUNTS.find(a => a.id === accountId);
            if (!currentAccount) return;

            pinBuffer = '';
            document.getElementById('pin-target-name').textContent = currentAccount.name;
            document.getElementById('pin-target-number').textContent = 'Account #' + currentAccount.id;
            document.getElementById('login-message').innerHTML = '';
            updatePinDisplay();
            showScreen('screen-login');
        }

        function cancelLogin() {
            pinBuffer = '';
            currentAccount = null;
            showScreen('screen-select');
        }

        // ===== CREATE ACCOUNT =====
        function showCreateAccount() {
            document.getElementById('new-name').value = '';
            document.getElementById('new-pin').value = '';
            document.getElementById('new-pin-confirm').value = '';
            document.getElementById('new-balance').value = '';
            document.getElementById('create-message').innerHTML = '';
            showScreen('screen-create');
        }

        function createAccount() {
            const name = document.getElementById('new-name').value.trim();
            const pin = document.getElementById('new-pin').value;
            const pinConfirm = document.getElementById('new-pin-confirm').value;
            const balance = parseFloat(document.getElementById('new-balance').value) || 0;

            if (!name || name.length < 2) {
                showMessage('create-message', 'Please enter a valid name (at least 2 characters).', 'error');
                return;
            }

            if (!/^\d{4}$/.test(pin)) {
                showMessage('create-message', 'PIN must be exactly 4 digits (numbers only).', 'error');
                return;
            }

            if (pin !== pinConfirm) {
                showMessage('create-message', 'PINs do not match. Please confirm your PIN.', 'error');
                return;
            }

            if (balance < 0 || balance > 999999) {
                showMessage('create-message', 'Starting balance must be between $0 and $999,999.', 'error');
                return;
            }

            const newAccount = {
                id: nextAccountId++,
                name: name,
                pin: pin,
                balance: balance,
                dailyWithdrawn: 0,
                history: [],
                pinAttempts: 0
            };

            ACCOUNTS.push(newAccount);
            renderAccounts();

            showMessage('create-message', `Account created successfully! Account #${newAccount.id}`, 'success');

            setTimeout(() => {
                showScreen('screen-select');
            }, 1500);
        }

        // ===== PIN SYSTEM =====
        function enterDigit(digit) {
            if (pinBuffer.length < 4) {
                pinBuffer += digit;
                updatePinDisplay();
            }
        }

        function clearPin() {
            pinBuffer = '';
            updatePinDisplay();
            document.getElementById('login-message').innerHTML = '';
        }

        function updatePinDisplay() {
            const dots = document.querySelectorAll('#pin-display .pin-dot');
            dots.forEach((dot, i) => {
                dot.classList.toggle('filled', i < pinBuffer.length);
                dot.classList.remove('error');
            });
        }

        function submitPin() {
            if (!currentAccount) return;

            if (pinBuffer.length !== 4) {
                showMessage('login-message', 'Please enter a 4-digit PIN.', 'error');
                shakePin();
                return;
            }

            if (pinBuffer === currentAccount.pin) {
                currentAccount.pinAttempts = 0;
                pinBuffer = '';
                updatePinDisplay();
                document.getElementById('menu-welcome').textContent = 'Welcome, ' + currentAccount.name;
                showScreen('screen-menu');
            } else {
                currentAccount.pinAttempts++;
                pinBuffer = '';
                updatePinDisplay();

                const remaining = CONFIG.maxPinAttempts - currentAccount.pinAttempts;

                if (currentAccount.pinAttempts >= Config.maxPinAttempts) {
                    startLockout();
                } else {
                    showMessage('login-message', `Invalid PIN. Attempts remaining: ${remaining}`, 'error');
                    shakePin();
                }
            }
        }

        function shakePin() {
            document.querySelectorAll('#pin-display .pin-dot').forEach(d => d.classList.add('error'));
            setTimeout(() => {
                document.querySelectorAll('#pin-display .pin-dot').forEach(d => d.classList.remove('error'));
            }, 500);
        }

        function startLockout() {
            showScreen('screen-lockout');
            let timeLeft = CONFIG.lockoutTime;
            document.getElementById('lockout-timer').textContent = timeLeft;

            lockoutInterval = setInterval(() => {
                timeLeft--;
                document.getElementById('lockout-timer').textContent = timeLeft;
                if (timeLeft <= 0) {
                    clearInterval(lockoutInterval);
                    if (currentAccount) currentAccount.pinAttempts = 0;
                    showScreen('screen-select');
                }
            }, 1000);
        }

        // ===== BANKING OPERATIONS =====
        function processDeposit() {
            const input = document.getElementById('deposit-amount');
            const amount = parseFloat(input.value);

            if (isNaN(amount) || amount <= 0) {
                showMessage('deposit-message', 'Amount must be greater than zero.', 'error');
                return;
            }

            if (amount > 999999) {
                showMessage('deposit-message', 'Amount exceeds system limit. Overflow detected.', 'error');
                return;
            }

            if (amount >= CONFIG.largeThreshold) {
                pendingAction = 'deposit';
                pendingAmount = amount;
                showConfirmModal(amount);
                return;
            }

            executeDeposit(amount);
        }

        function executeDeposit(amount) {
            const newBalance = currentAccount.balance + amount;
            if (newBalance > 999999999) {
                showMessage('deposit-message', 'Amount too large! Overflow detected.', 'error');
                return;
            }

            currentAccount.balance = newBalance;
            addToHistory('deposit', amount, currentAccount.balance);

            document.getElementById('deposit-balance').textContent = formatMoney(currentAccount.balance);
            document.getElementById('deposit-amount').value = '';

            showMessage('deposit-message', `Deposit of $${formatMoney(amount)} completed successfully.`, 'success');
        }

        function processWithdraw() {
            const input = document.getElementById('withdraw-amount');
            const amount = parseFloat(input.value);

            if (isNaN(amount) || amount <= 0) {
                showMessage('withdraw-message', 'Amount must be greater than zero.', 'error');
                return;
            }

            if (amount > 999999) {
                showMessage('withdraw-message', 'Amount exceeds system limit.', 'error');
                return;
            }

            if (currentAccount.dailyWithdrawn + amount > CONFIG.dailyLimit) {
                const remaining = CONFIG.dailyLimit - currentAccount.dailyWithdrawn;
                showMessage('withdraw-message', `Exceeds daily withdrawal limit. Remaining: $${formatMoney(remaining)}`, 'warning');
                return;
            }

            if (amount > currentAccount.balance) {
                showMessage('withdraw-message', 'Insufficient funds. Transaction cancelled.', 'error');
                return;
            }

            if (amount >= CONFIG.largeThreshold) {
                pendingAction = 'withdraw';
                pendingAmount = amount;
                showConfirmModal(amount);
                return;
            }

            executeWithdraw(amount);
        }

        function executeWithdraw(amount) {
            currentAccount.balance -= amount;
            currentAccount.dailyWithdrawn += amount;
            addToHistory('withdraw', amount, currentAccount.balance);

            document.getElementById('withdraw-balance').textContent = formatMoney(currentAccount.balance);
            document.getElementById('withdraw-amount').value = '';
            updateLimitBar();

            showMessage('withdraw-message', `Withdrawal of $${formatMoney(amount)} completed successfully.`, 'success');
        }

        // ===== CONFIRMATION MODAL =====
        function showConfirmModal(amount) {
            document.getElementById('modal-text').innerHTML =
                `You are about to process a transaction of <strong>$${formatMoney(amount)}</strong>.<br>Do you want to proceed?`;
            document.getElementById('confirm-modal').classList.add('active');
        }

        function cancelConfirm() {
            document.getElementById('confirm-modal').classList.remove('active');

            if (pendingAction === 'deposit') {
                showMessage('deposit-message', 'Large transaction cancelled by user.', 'warning');
            } else if (pendingAction === 'withdraw') {
                showMessage('withdraw-message', 'Large transaction cancelled by user.', 'warning');
            }

            pendingAction = null;
            pendingAmount = 0;
        }

        function confirmAction() {
            document.getElementById('confirm-modal').classList.remove('active');

            if (pendingAction === 'deposit') {
                executeDeposit(pendingAmount);
            } else if (pendingAction === 'withdraw') {
                executeWithdraw(pendingAmount);
            }

            pendingAction = null;
            pendingAmount = 0;
        }

        // ===== HISTORY =====
        function addToHistory(type, amount, balance) {
            currentAccount.history.unshift({ type, amount, balance, time: new Date() });
            if (currentAccount.history.length > CONFIG.maxHistory) {
                currentAccount.history.pop();
            }
        }

        function showHistory() {
            const content = document.getElementById('history-content');

            if (!currentAccount.history || currentAccount.history.length === 0) {
                content.innerHTML = `
                    <div class="message info">
                        <span class="message-icon">&#9432;</span>
                        <span>No transactions recorded yet. Make a deposit or withdrawal to see history.</span>
                    </div>`;
            } else {
                let html = `
                    <table class="history-table">
                        <thead>
                            <tr>
                                <th>#</th>
                                <th>Type</th>
                                <th>Amount</th>
                                <th>Balance</th>
                            </tr>
                        </thead>
                        <tbody>`;

                currentAccount.history.forEach((tx, i) => {
                    const typeClass = tx.type === 'deposit' ? 'deposit' : 'withdraw';
                    const typeLabel = tx.type === 'deposit' ? 'DEPOSIT' : 'WITHDRAW';
                    const amountClass = tx.type === 'deposit' ? 'positive' : 'negative';
                    const sign = tx.type === 'deposit' ? '+' : '-';

                    html += `
                        <tr>
                            <td>${i + 1}</td>
                            <td><span class="tx-type ${typeClass}">${typeLabel}</span></td>
                            <td class="tx-amount ${amountClass}">${sign}$${formatMoney(tx.amount)}</td>
                            <td class="tx-balance">$${formatMoney(tx.balance)}</td>
                        </tr>`;
                });

                html += '</tbody></table>';
                content.innerHTML = html;
            }

            showScreen('screen-history');
        }

        // ===== BALANCE & INFO =====
        function showBalance() {
            showScreen('screen-balance');
        }

        function showAccountInfo() {
            showScreen('screen-info');
        }

        function showChangePin() {
            document.getElementById('old-pin').value = '';
            document.getElementById('change-new-pin').value = '';
            document.getElementById('change-confirm-pin').value = '';
            document.getElementById('changepin-message').innerHTML = '';
            showScreen('screen-changepin');
        }

        function processChangePin() {
            const oldPin = document.getElementById('old-pin').value;
            const newPin = document.getElementById('change-new-pin').value;
            const confirmPin = document.getElementById('change-confirm-pin').value;

            if (oldPin !== currentAccount.pin) {
                showMessage('changepin-message', 'Current PIN is incorrect.', 'error');
                return;
            }

            if (!/^\d{4}$/.test(newPin)) {
                showMessage('changepin-message', 'New PIN must be exactly 4 digits.', 'error');
                return;
            }

            if (newPin === currentAccount.pin) {
                showMessage('changepin-message', 'New PIN cannot be the same as old PIN.', 'warning');
                return;
            }

            if (newPin !== confirmPin) {
                showMessage('changepin-message', 'New PINs do not match.', 'error');
                return;
            }

            currentAccount.pin = newPin;
            showMessage('changepin-message', 'PIN updated successfully! Please use your new PIN next time.', 'success');

            setTimeout(() => {
                showScreen('screen-menu');
            }, 2000);
        }

        // ===== LIMIT BARS =====
        function updateLimitBar() {
            const pct = (currentAccount.dailyWithdrawn / CONFIG.dailyLimit) * 100;
            const fill = document.getElementById('limit-fill');
            const text = document.getElementById('limit-text');

            fill.style.width = pct + '%';
            text.textContent = `$${formatMoney(currentAccount.dailyWithdrawn)} / $${formatMoney(CONFIG.dailyLimit)}`;

            fill.className = 'limit-fill ' + (pct > 80 ? 'danger' : pct > 50 ? 'warning' : 'safe');
        }

        function updateBalanceLimitBar() {
            const pct = (currentAccount.dailyWithdrawn / CONFIG.dailyLimit) * 100;
            const fill = document.getElementById('balance-limit-fill');
            const text = document.getElementById('balance-limit-text');

            fill.style.width = pct + '%';
            text.textContent = `$${formatMoney(currentAccount.dailyWithdrawn)} / $${formatMoney(CONFIG.dailyLimit)}`;

            fill.className = 'limit-fill ' + (pct > 80 ? 'danger' : pct > 50 ? 'warning' : 'safe');
        }

        // ===== UTILITIES =====
        function showMessage(elementId, text, type) {
            const icons = { success: '&#10003;', error: '&#10007;', warning: '&#9888;', info: '&#9432;' };
            document.getElementById(elementId).innerHTML = `
                <div class="message ${type}">
                    <span class="message-icon">${icons[type]}</span>
                    <span>${text}</span>
                </div>`;
        }

        function formatMoney(num) {
            return num.toLocaleString('en-US', { minimumFractionDigits: 0, maximumFractionDigits: 0 });
        }

        function logout() {
            if (currentAccount) currentAccount.pinAttempts = 0;
            currentAccount = null;
            pinBuffer = '';
            renderAccounts();
            showScreen('screen-select');
        }

        // Keyboard support for PIN
        document.addEventListener('keydown', (e) => {
            if (!document.getElementById('screen-login').classList.contains('active')) return;

            if (e.key >= '0' && e.key <= '9') enterDigit(e.key);
            if (e.key === 'Enter') submitPin();
            if (e.key === 'Backspace' || e.key === 'Escape') clearPin();
        });