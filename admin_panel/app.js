// The Forge Admin Logic - Production Grade
// SHARED CRYPTO CONSTANTS (Must match Flutter app)
const MASTER_KEY = "SIGNAL_FORGE_PRO_MASTER_KEY_2026"; // 32 chars
const FIXED_IV = "FORGE_IV_SYNC_26"; // 16 chars

const ADMIN_HASH = "8c6976e5b5410415bde908bd4dee15dfb167a9c873fc4bb8a81f6f2ab448a918"; // SHA-256 of "admin"

// UI Elements
const authScreen = document.getElementById('auth-screen');
const dashboardScreen = document.getElementById('dashboard-screen');
const passInput = document.getElementById('admin-password');
const loginBtn = document.getElementById('login-btn');
const authError = document.getElementById('auth-error');
const logoutBtn = document.getElementById('logout-btn');

const hwInput = document.getElementById('hw-fingerprint');
const validitySelect = document.getElementById('validity-period');
const generateBtn = document.getElementById('generate-btn');
const resultContainer = document.getElementById('result-container');
const licenseOutput = document.getElementById('license-output');
const copyBtn = document.getElementById('copy-btn');
const expiryDisplay = document.getElementById('expiry-display');

// Authentication
loginBtn.addEventListener('click', () => {
    const inputPass = passInput.value;
    const hash = CryptoJS.SHA256(inputPass).toString();
    
    if (hash === ADMIN_HASH) {
        authScreen.classList.remove('active');
        authScreen.classList.add('hidden');
        
        setTimeout(() => {
            dashboardScreen.classList.remove('hidden');
            dashboardScreen.classList.add('active');
        }, 400);
    } else {
        authError.innerText = "ACCESS DENIED: Invalid Passphrase";
        passInput.value = '';
    }
});

logoutBtn.addEventListener('click', () => {
    dashboardScreen.classList.remove('active');
    dashboardScreen.classList.add('hidden');
    passInput.value = '';
    authError.innerText = '';
    resultContainer.classList.add('hidden');
    hwInput.value = '';
    
    setTimeout(() => {
        authScreen.classList.remove('hidden');
        authScreen.classList.add('active');
    }, 400);
});

// License Generation
generateBtn.addEventListener('click', () => {
    const hwid = hwInput.value.trim();
    const period = validitySelect.value;
    
    if (!hwid) {
        alert("Please enter a valid Hardware Fingerprint.");
        return;
    }

    // Calculate Expiry Timestamp
    let now = new Date();
    let expiryDate;

    if (period === 'trial') {
        expiryDate = new Date(now.getTime() + (3 * 24 * 60 * 60 * 1000)); // 3 Days
    } else {
        const months = parseInt(period);
        expiryDate = new Date(now.setMonth(now.getMonth() + months));
    }

    const expiryTimestamp = expiryDate.getTime();

    // 1. Prepare JSON Payload
    const payload = JSON.stringify({
        hwid: hwid,
        expiry: expiryTimestamp
    });

    // 2. Encrypt using AES-256-CBC with explicit Key and IV
    // Convert Key and IV to CryptoJS WordArrays
    const key = CryptoJS.enc.Utf8.parse(MASTER_KEY);
    const iv = CryptoJS.enc.Utf8.parse(FIXED_IV);

    const encrypted = CryptoJS.AES.encrypt(payload, key, {
        iv: iv,
        mode: CryptoJS.mode.CBC,
        padding: CryptoJS.pad.Pkcs7
    });

    // 3. Output as Base64 string
    const finalLicense = encrypted.toString(); // CryptoJS encrypted.toString() is the base64 ciphertext

    // Display
    licenseOutput.value = finalLicense;
    
    const formattedDate = expiryDate.toLocaleDateString('en-US', { 
        year: 'numeric', month: 'long', day: 'numeric',
        hour: '2-digit', minute: '2-digit'
    });
    
    expiryDisplay.innerHTML = `Valid until: <span>${formattedDate}</span>`;
    resultContainer.classList.remove('hidden');
});

// Copy to Clipboard
copyBtn.addEventListener('click', () => {
    licenseOutput.select();
    document.execCommand('copy');
    copyBtn.innerText = "✓ COPIED";
    setTimeout(() => {
        copyBtn.innerText = "📋 COPY";
    }, 2000);
});

// Allow Enter key to submit login
passInput.addEventListener('keypress', function (e) {
    if (e.key === 'Enter') {
        loginBtn.click();
    }
});
