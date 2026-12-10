let allDesigns = [];
let allDesigners = [];
let allFeedback = [];
let allDesignReviews = [];
let feedbackError = null;
let designReviewsError = null;
let currentSection = 'overview';
let designFilter = 'pending';
let designDesignerFilter = 'all';
let applicationFilter = 'pending';
let feedbackSort = 'newest';
let designReviewSort = 'newest';
const expandedReviewDesignerIds = new Set();
let notificationSort = 'all';
let accountNotifications = [];

function escapeHtml(value) {
    return String(value ?? '').replace(/[&<>"']/g, (character) => ({
        '&': '&amp;',
        '<': '&lt;',
        '>': '&gt;',
        '"': '&quot;',
        "'": '&#39;',
    })[character]);
}

function safeImageUrl(value) {
    const imageUrl = safeImageSource(value);
    return imageUrl ? escapeHtml(imageUrl) : '';
}

function safeImageSource(value) {
    try {
        const url = new URL(value);
        return ['http:', 'https:'].includes(url.protocol) ? url.href : '';
    } catch {
        return '';
    }
}

function modelFileNameForTemplate(template) {
    if (template === 'crop_top') return 'crop_top.glb';
    return 'shirt.glb';
}

function design3dPreviewUrl(design) {
    const previewUrl = new URL('tryon/index.html', window.location.href);
    previewUrl.searchParams.set('mode', '3d');
    previewUrl.searchParams.set('autoRotate', 'false');
    previewUrl.searchParams.set('model', modelFileNameForTemplate(design.garment_template));
    if (design.pattern_mode) previewUrl.searchParams.set('patternMode', design.pattern_mode);
    const frontImageUrl = safeImageSource(design.front_image_url);
    const backImageUrl = safeImageSource(design.back_image_url);
    if (frontImageUrl) previewUrl.searchParams.set('front', frontImageUrl);
    if (backImageUrl) previewUrl.searchParams.set('back', backImageUrl);
    for (const [parameter, column] of [
        ['frontScale', 'front_print_scale'],
        ['frontOffsetX', 'front_print_offset_x'],
        ['frontOffsetY', 'front_print_offset_y'],
        ['backScale', 'back_print_scale'],
        ['backOffsetX', 'back_print_offset_x'],
        ['backOffsetY', 'back_print_offset_y'],
    ]) {
        const value = Number(design[column]);
        if (Number.isFinite(value)) previewUrl.searchParams.set(parameter, String(value));
    }
    if (/^#[0-9a-f]{6}$/i.test(design.shirt_color || '')) {
        previewUrl.searchParams.set('color', design.shirt_color);
    }
    return previewUrl.href;
}

function formatDate(value) {
    const date = new Date(value);
    return Number.isNaN(date.getTime()) ? '—' : date.toLocaleDateString();
}

function createTextElement(tagName, className, text) {
    const element = document.createElement(tagName);
    if (className) element.className = className;
    if (text !== undefined && text !== null) element.textContent = String(text);
    return element;
}

function createEmptyState(iconClass, title, description) {
    const state = createTextElement('div', 'empty-state');
    const icon = createTextElement('span', 'empty-state-icon');
    icon.append(createTextElement('i', iconClass));
    state.append(
        icon,
        createTextElement('h3', '', title),
        createTextElement('p', '', description),
    );
    return state;
}

function createErrorNotice(message) {
    return createTextElement(
        'div',
        'rounded-xl border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-800',
        message,
    );
}

function appendStarRating(parent, rating, className, spacingClass = '') {
    const value = Number(rating);
    if (!Number.isFinite(value) || value <= 0) return;
    const stars = Math.max(0, Math.min(5, Math.round(value)));
    const label = createTextElement(
        'p',
        [className, spacingClass].filter(Boolean).join(' '),
        `${'★'.repeat(stars)}${'☆'.repeat(5 - stars)}`,
    );
    label.setAttribute('aria-label', `${stars} out of 5 stars`);
    parent.append(label);
}

function showDashboardError(message) {
    let banner = document.getElementById('dashboard-error');
    if (!banner) {
        banner = document.createElement('div');
        banner.id = 'dashboard-error';
        banner.setAttribute('role', 'alert');
        banner.className = 'mb-6 rounded-xl border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-800';
        document.querySelector('main header')?.insertAdjacentElement('afterend', banner);
    }
    banner.textContent = message;
    banner.classList.remove('hidden');
}

function clearDashboardError() {
    document.getElementById('dashboard-error')?.classList.add('hidden');
}

async function edgeFunctionErrorMessage(error) {
    if (error?.context instanceof Response) {
        try {
            const body = await error.context.clone().json();
            if (typeof body?.error === 'string' && body.error) return body.error;
        } catch (parseError) {
            console.warn('Could not read the Edge Function error response:', parseError);
        }
    }
    return error?.message || String(error);
}

function updateAdminIdentity(session) {
    const email = session?.user?.email || 'Administrator';
    const initials = email.split('@')[0].split(/[._-]/).filter(Boolean).slice(0, 2)
        .map((part) => part[0]).join('').toUpperCase() || 'AD';
    for (const id of ['admin-name', 'topbar-admin-name']) {
        const element = document.getElementById(id);
        if (element) element.textContent = email;
    }
    for (const id of ['admin-avatar', 'topbar-avatar']) {
        const element = document.getElementById(id);
        if (element) element.textContent = initials;
    }
}

async function checkAuth() {
    try {
        await closetxSupabaseReady;
        const { data, error } = await closetxSupabase.auth.getSession();
        if (error) throw error;
        if (!data.session) {
            window.location.replace('login.html');
            return false;
        }
        if (!(await isClosetXAdmin())) {
            const { error: signOutError } = await closetxSupabase.auth.signOut();
            if (signOutError) throw signOutError;
            window.location.replace('login.html');
            return false;
        }
        updateAdminIdentity(data.session);
        return true;
    } catch (error) {
        console.error('Admin authorization failed:', error);
        showDashboardError(`Could not connect or verify admin access: ${error.message}`);
        return false;
    }
}

document.addEventListener('DOMContentLoaded', async () => {
    bindDashboardControls();
    if (await checkAuth()) {
        await loadDashboard();
        window.setInterval(loadAccountNotifications, 12000);
    }
});

function bindDashboardControls() {
    document.getElementById('global-search')?.addEventListener('input', applyCurrentSearch);
    document.getElementById('recalculate-shirt-colors')
        ?.addEventListener('click', recalculateAllShirtColors);
    const sidebar = document.querySelector('.dashboard-sidebar');
    const sidebarToggle = document.getElementById('sidebar-collapse-toggle');
    const setSidebarCollapsed = (collapsed) => {
        sidebar?.classList.toggle('is-collapsed', collapsed);
        sidebarToggle?.setAttribute('aria-expanded', String(!collapsed));
        sidebarToggle?.setAttribute(
            'aria-label',
            `${collapsed ? 'Expand' : 'Collapse'} navigation`,
        );
        if (sidebarToggle) {
            sidebarToggle.title = `${collapsed ? 'Expand' : 'Collapse'} navigation`;
        }
        try {
            localStorage.setItem('closetx-admin-sidebar-collapsed', String(collapsed));
        } catch (error) {
            console.warn('Could not save sidebar preference:', error);
        }
    };
    if (sidebar && sidebarToggle) {
        try {
            setSidebarCollapsed(
                localStorage.getItem('closetx-admin-sidebar-collapsed') === 'true',
            );
        } catch (error) {
            console.warn('Could not load sidebar preference:', error);
        }
        sidebarToggle.addEventListener('click', () => {
            setSidebarCollapsed(!sidebar.classList.contains('is-collapsed'));
        });
    }
    document.getElementById('notification-button')?.addEventListener('click', () => {
        const panel = document.getElementById('notification-panel');
        const isHidden = panel?.classList.contains('hidden');
        document.querySelectorAll('.notification-panel').forEach((box) => box.classList.add('hidden'));
        if (isHidden) {
            panel?.classList.remove('hidden');
            renderNotifications();
        }
    });
    document.querySelectorAll('[data-notification-sort]').forEach((button) => {
        button.addEventListener('click', () => {
            const sort = button.dataset.notificationSort;
            if (sort) {
                notificationSort = sort;
                document.querySelectorAll('.notification-sort-tab').forEach((tab) => tab.classList.toggle('active', tab.dataset.notificationSort === sort));
                document.querySelector('.notification-sort-button')?.setAttribute('data-notification-sort', sort);
                renderNotifications();
            }
        });
    });
    document.addEventListener('click', (event) => {
        const panel = document.getElementById('notification-panel');
        if (!panel) return;
        const clickedWithin = panel.contains(event.target) || document.getElementById('notification-button')?.contains(event.target);
        if (!clickedWithin) panel.classList.add('hidden');
    });
    document.querySelectorAll('[data-design-filter]').forEach((button) => {
        button.addEventListener('click', () => {
            designFilter = button.dataset.designFilter;
            document.querySelectorAll('[data-design-filter]').forEach((tab) => tab.classList.toggle('active', tab === button));
            renderPendingDesigns();
        });
    });
    document.getElementById('design-designer-filter')?.addEventListener('change', (event) => {
        designDesignerFilter = event.target.value;
        renderPendingDesigns();
    });
    document.querySelectorAll('[data-application-filter]').forEach((button) => {
        button.addEventListener('click', () => {
            applicationFilter = button.dataset.applicationFilter;
            document.querySelectorAll('[data-application-filter]').forEach((tab) => tab.classList.toggle('active', tab === button));
            renderApplications();
        });
    });
    document.querySelectorAll('[data-app-feedback-sort]').forEach((button) => {
        button.addEventListener('click', () => {
            feedbackSort = button.dataset.appFeedbackSort;
            document.querySelectorAll('[data-app-feedback-sort]').forEach((tab) => tab.classList.toggle('active', tab === button));
            renderFeedback();
        });
    });
    document.querySelectorAll('[data-design-review-sort]').forEach((button) => {
        button.addEventListener('click', () => {
            designReviewSort = button.dataset.designReviewSort;
            document.querySelectorAll('[data-design-review-sort]').forEach((tab) => tab.classList.toggle('active', tab === button));
            renderDesignReviews();
        });
    });
    for (const modalId of ['approvalModal', 'applicationModal']) {
        document.getElementById(modalId)?.addEventListener('click', (event) => {
            if (event.target.id === modalId) closeModal(modalId);
        });
    }
    document.addEventListener('keydown', (event) => {
        if (event.key === 'Escape') {
            closeModal('approvalModal');
            closeModal('applicationModal');
        }
        if (event.key === '/' && !['INPUT', 'TEXTAREA'].includes(document.activeElement?.tagName)) {
            event.preventDefault();
            document.getElementById('global-search')?.focus();
        }
    });
}

function applyCurrentSearch() {
    const query = document.getElementById('global-search')?.value.trim().toLowerCase() || '';
    const section = document.getElementById(`${currentSection}-section`);
    section?.querySelectorAll('[data-searchable]').forEach((row) => {
        row.classList.toggle('hidden', !row.textContent.toLowerCase().includes(query));
    });
    section?.querySelectorAll('[data-review-brand-group]').forEach((group) => {
        const designerId = group.dataset.reviewBrandGroup;
        const expanded = query
            ? !group.classList.contains('hidden')
            : expandedReviewDesignerIds.has(designerId);
        const panel = group.querySelector('[data-review-brand-panel]');
        const button = group.querySelector('[data-review-brand-toggle]');
        setReviewPanelExpanded(panel, button, expanded);
    });
}

function setReviewPanelExpanded(panel, button, expanded) {
    if (!panel || !button) return;
    panel.classList.toggle('is-open', expanded);
    panel.inert = !expanded;
    panel.setAttribute('aria-hidden', String(!expanded));
    button.setAttribute('aria-expanded', String(expanded));
    const icon = button.querySelector('i');
    icon?.classList.toggle('fa-chevron-down', !expanded);
    icon?.classList.toggle('fa-chevron-up', expanded);
}

async function loadAccountNotifications() {
    try {
        await closetxSupabaseReady;
        const { data, error } = await closetxSupabase.functions.invoke(
            'admin-account-security',
            { body: { action: 'list' } },
        );
        if (error) throw error;
        accountNotifications = Array.isArray(data?.notifications) ? data.notifications : [];
        renderNotifications();
        const unreadCount = accountNotifications.filter((item) => item.status === 'unread').length;
        const pendingCount = (allDesigners?.filter((item) => item.application_status === 'pending').length || 0)
            + (allDesigns?.filter((item) => item.status === 'pending').length || 0);
        document.getElementById('notification-count').textContent = String(pendingCount + unreadCount);
    } catch (error) {
        console.error('Could not load account notifications:', error);
    }
}

async function unlockAccount(userId, button) {
    if (!button) return;
    button.disabled = true;
    try {
        await closetxSupabaseReady;
        const { data, error } = await closetxSupabase.functions.invoke(
            'admin-account-security',
            { body: { action: 'unlock', userId } },
        );
        if (error) throw error;
        if (!data?.success) throw new Error(data?.error || 'Could not unlock account.');
        await loadAccountNotifications();
        showDashboardError('');
    } catch (error) {
        const message = await edgeFunctionErrorMessage(error);
        showDashboardError(`Could not unlock account: ${message}`);
        button.disabled = false;
    }
}

async function loadDashboard() {
    clearDashboardError();
    try {
        feedbackError = null;
        designReviewsError = null;
        const [, , appFeedbackResult, saveCounts, shopperCount] = await Promise.all([
            loadDesigns(),
            loadDesigners(),
            loadFeedback().then(() => ({ success: true })).catch((error) => ({ success: false, error })),
            loadDesignSaveCounts(),
            loadShopperCount(),
        ]);
        await loadAccountNotifications();
        if (!appFeedbackResult.success) {
            feedbackError = appFeedbackResult.error;
            console.error('Could not load app feedback:', appFeedbackResult.error);
        }
        const designReviewsResult = await loadDesignReviews()
            .then(() => ({ success: true }))
            .catch((error) => ({ success: false, error }));
        if (!designReviewsResult.success) {
            designReviewsError = designReviewsResult.error;
            console.error('Could not load design reviews:', designReviewsResult.error);
        }
        allDesigns = allDesigns.map((design) => ({
            ...design,
            save_count: saveCounts.get(design.id) || 0,
        }));
        renderStats(shopperCount);
        renderRecentActivity();
        renderCharts();
        showSection(currentSection);
    } catch (error) {
        console.error('Could not load admin dashboard:', error);
        document.body.classList.add('load-failed');
        showDashboardError(`Could not load dashboard data: ${error.message}`);
    }
}

async function loadDesignSaveCounts() {
    const { data, error } = await closetxSupabase.rpc('get_design_save_counts');
    if (error) throw new Error(`Could not load shopper saves: ${error.message}`);
    return new Map((data || []).map((row) => [row.design_id, Number(row.save_count)]));
}

async function loadShopperCount() {
    const { count, error } = await closetxSupabase
        .from('profiles')
        .select('id', { count: 'exact', head: true })
        .eq('role', 'shopper');
    if (error) throw new Error(`Could not load shopper count: ${error.message}`);
    return count ?? 0;
}

async function loadDesigns() {
    const { data, error } = await closetxSupabase
        .from('designs')
        .select('id, designer_id, brand_id, title, description, front_image_url, back_image_url, thumbnail_url, price, category, shirt_color, garment_template, pattern_mode, front_print_scale, front_print_offset_x, front_print_offset_y, back_print_scale, back_print_offset_x, back_print_offset_y, is_published, review_status, rejection_reason, created_at, brands(name, bio, location, logo_url)')
        .order('created_at', { ascending: false });
    if (error) throw new Error(`Could not load designs: ${error.message}`);

    allDesigns = (data || []).map((design) => ({
        ...design,
        status: design.review_status,
        designer: allDesigners.find((designer) => designer.id === design.designer_id)
            || { brand_name: design.brands?.name || 'ClosetX Designer' },
    }));
}

async function loadAllDesignColorSources() {
    const pageSize = 500;
    const designs = [];
    for (let offset = 0; ; offset += pageSize) {
        const { data, error } = await closetxSupabase
            .from('designs')
            .select('id, title, front_image_url, back_image_url')
            .order('created_at', { ascending: true })
            .order('id', { ascending: true })
            .range(offset, offset + pageSize - 1);
        if (error) throw new Error(`Could not load designs for color matching: ${error.message}`);
        designs.push(...(data || []));
        if (!data || data.length < pageSize) return designs;
    }
}

function artworkImageUrl(value) {
    const source = safeImageSource(value);
    if (!source) throw new Error('A design is missing a valid artwork URL.');
    const url = new URL(source);
    const projectUrl = new URL(closetxSupabase.supabaseUrl);
    if (url.origin !== projectUrl.origin
        || !url.pathname.startsWith('/storage/v1/object/public/design-images/')) {
        throw new Error('A design artwork URL is outside the public design-images bucket.');
    }
    return url.href;
}

function loadArtworkPixels(url) {
    return new Promise((resolve, reject) => {
        const image = new Image();
        image.crossOrigin = 'anonymous';
        image.onload = () => {
            try {
                const canvas = document.createElement('canvas');
                canvas.width = 64;
                canvas.height = 64;
                const context = canvas.getContext('2d', { willReadFrequently: true });
                if (!context) throw new Error('Could not create an artwork color sampler.');
                context.drawImage(image, 0, 0, canvas.width, canvas.height);
                resolve(context.getImageData(0, 0, canvas.width, canvas.height).data);
            } catch (error) {
                reject(error);
            }
        };
        image.onerror = () => reject(new Error('Could not load a design artwork image.'));
        image.src = url;
    });
}

function dominantArtworkColorFromPixels(images) {
    const buckets = new Map();
    for (const pixels of images) {
        for (let index = 0; index + 3 < pixels.length; index += 4) {
            if (pixels[index + 3] < 128) continue;
            const red = pixels[index];
            const green = pixels[index + 1];
            const blue = pixels[index + 2];
            const key = ((red >> 3) << 10) | ((green >> 3) << 5) | (blue >> 3);
            let bucket = buckets.get(key);
            if (!bucket) {
                bucket = { red: 0, green: 0, blue: 0, count: 0 };
                buckets.set(key, bucket);
            }
            bucket.red += red;
            bucket.green += green;
            bucket.blue += blue;
            bucket.count++;
        }
    }

    let dominant = null;
    for (const bucket of buckets.values()) {
        if (!dominant || bucket.count > dominant.count) dominant = bucket;
    }
    if (!dominant) throw new Error('The artwork has no visible pixels to sample.');
    const channels = [dominant.red, dominant.green, dominant.blue]
        .map((channel) => Math.round(channel / dominant.count)
            .toString(16).padStart(2, '0'));
    return `#${channels.join('')}`.toUpperCase();
}

async function matchDesignArtworkColor(design) {
    const images = await Promise.all([
        loadArtworkPixels(artworkImageUrl(design.front_image_url)),
        loadArtworkPixels(artworkImageUrl(design.back_image_url)),
    ]);
    return {
        id: design.id,
        color: dominantArtworkColorFromPixels(images),
    };
}

async function mapWithConcurrency(items, concurrency, callback) {
    const results = new Array(items.length);
    let nextIndex = 0;
    const workers = Array.from(
        { length: Math.min(concurrency, items.length) },
        async () => {
            while (true) {
                const index = nextIndex++;
                if (index >= items.length) return;
                results[index] = await callback(items[index], index);
            }
        },
    );
    await Promise.all(workers);
    return results;
}

async function recalculateAllShirtColors() {
    const button = document.getElementById('recalculate-shirt-colors');
    const status = document.getElementById('shirt-color-status');
    if (!button || !status || button.disabled) return;
    button.disabled = true;
    status.textContent = 'Loading designs…';

    try {
        const designs = await loadAllDesignColorSources();
        if (!designs.length) {
            status.textContent = 'No designs to update.';
            return;
        }
        if (!window.confirm(
            `Recalculate and replace the saved shirt color for all ${designs.length} designs? `
            + 'This also replaces colors chosen manually.',
        )) {
            status.textContent = 'No colors were changed.';
            return;
        }

        let completed = 0;
        const updates = await mapWithConcurrency(designs, 3, async (design) => {
            const update = await matchDesignArtworkColor(design);
            completed++;
            status.textContent = `Analyzing artwork: ${completed} of ${designs.length}…`;
            return update;
        });

        const { data, error } = await closetxSupabase.rpc(
            'admin_bulk_set_design_shirt_colors',
            { p_updates: updates },
        );
        if (error) throw new Error(`Could not save the matched shirt colors: ${error.message}`);
        const updatedCount = Number(data);
        if (!Number.isInteger(updatedCount) || updatedCount !== designs.length) {
            throw new Error(`The database updated ${data} of ${designs.length} designs.`);
        }

        status.textContent = `Updated ${updatedCount} designs. Refresh the mobile app to see the changes.`;
        try {
            await refreshData();
        } catch (error) {
            console.error('Shirt colors were updated, but the dashboard did not refresh:', error);
            showDashboardError(`Shirt colors were updated, but the dashboard could not refresh: ${error.message}`);
        }
    } catch (error) {
        console.error('Could not recalculate shirt colors:', error);
        status.textContent = 'Color recalculation failed.';
        showDashboardError(`Could not recalculate all shirt colors: ${error.message}`);
    } finally {
        button.disabled = false;
    }
}

async function loadDesigners() {
    const { data: profiles, error: profileError } = await closetxSupabase
        .from('profiles')
        .select('id, email, full_name, role, designer_status, designer_rejection_reason, created_at')
        .eq('role', 'designer')
        .order('created_at', { ascending: false });
    if (profileError) throw new Error(`Could not load designer applications: ${profileError.message}`);

    const { data: brands, error: brandError } = await closetxSupabase
        .from('brands')
        .select('id, owner_id, name, bio, location, logo_url, created_at');
    if (brandError) throw new Error(`Could not load designer brands: ${brandError.message}`);

    const brandsByOwner = new Map((brands || []).map((brand) => [brand.owner_id, brand]));
    allDesigners = (profiles || []).map((profile) => {
        const brand = brandsByOwner.get(profile.id);
        return {
            ...profile,
            user_id: profile.id,
            application_status: profile.designer_status,
            application_rejection_reason: profile.designer_rejection_reason,
            brand_name: brand?.name || '',
            location: brand?.location || '',
            bio: brand?.bio || '',
            profile_image_url: brand?.logo_url || '',
            brand_created_at: brand?.created_at || null,
        };
    });

    const designersById = new Map(allDesigners.map((designer) => [designer.id, designer]));
    allDesigns = allDesigns.map((design) => ({
        ...design,
        designer: designersById.get(design.designer_id)
            || { brand_name: design.brands?.name || 'ClosetX Designer' },
    }));
}

async function loadFeedback() {
    allFeedback = [];
    const { data, error } = await closetxSupabase
        .from('feedback')
        .select('id, user_id, author_name, author_email, message, rating, created_at')
        .order('created_at', { ascending: false });
    if (error) throw new Error(`Could not load customer feedback: ${error.message}`);
    allFeedback = data || [];
}

async function loadDesignReviews() {
    allDesignReviews = [];
    const { data, error } = await closetxSupabase
        .from('design_reviews')
        .select('id, design_id, user_id, author_name, rating, comment, created_at, profiles(full_name, email)')
        .order('created_at', { ascending: false });
    if (error) throw new Error(`Could not load design reviews: ${error.message}`);
    const designsById = new Map(allDesigns.map((design) => [design.id, design]));
    allDesignReviews = (data || [])
        .map((review) => ({ ...review, design: designsById.get(review.design_id) }))
        .filter((review) => review.design?.is_published);
}

function renderStats(shopperCount) {
    const stats = {
        pending: allDesigns.filter((design) => design.status === 'pending').length,
        approved: allDesigns.filter((design) => design.status === 'approved').length,
        rejected: allDesigns.filter((design) => design.status === 'rejected').length,
        applications: allDesigners.filter((designer) => designer.application_status === 'pending').length,
        designers: allDesigners.filter((designer) => designer.application_status === 'approved').length,
        registeredDesigners: allDesigners.length,
        shoppers: shopperCount,
        feedback: allFeedback.length,
        saves: allDesigns.reduce((total, design) => total + (design.save_count || 0), 0),
    };
    const metrics = [
        {
            value: stats.registeredDesigners + stats.shoppers,
            label: 'Active users',
            detail: `${stats.registeredDesigners} designer${stats.registeredDesigners === 1 ? '' : 's'} · ${stats.shoppers} shopper${stats.shoppers === 1 ? '' : 's'}`,
            icon: 'fa-users',
            tone: 'metric-emerald',
        },
        {
            value: stats.applications,
            label: 'Pending applications',
            icon: 'fa-id-card',
            tone: 'metric-amber',
            section: 'applications',
        },
        {
            value: stats.pending,
            label: 'Designs awaiting review',
            icon: 'fa-images',
            tone: 'metric-slate',
            section: 'pending',
        },
        {
            value: stats.designers,
            label: 'Accepted designers',
            icon: 'fa-users',
            tone: 'metric-emerald',
            section: 'designers',
        },
        {
            value: stats.feedback,
            label: 'Customer feedback',
            icon: 'fa-comment-dots',
            tone: 'metric-slate',
            section: 'feedback',
        },
        {
            value: stats.saves,
            label: 'Shopper saves',
            icon: 'fa-bookmark',
            tone: 'metric-slate',
            section: 'favorites',
        },
    ];
    const metricCards = metrics.map((metric) => {
        const card = createTextElement(metric.section ? 'button' : 'div', 'metric-card');
        if (metric.section) {
            card.type = 'button';
            card.addEventListener('click', () => showSection(metric.section));
        }
        const icon = createTextElement('span', `metric-icon ${metric.tone}`);
        const iconGlyph = createTextElement('i', `fas ${metric.icon}`);
        iconGlyph.setAttribute('aria-hidden', 'true');
        icon.append(iconGlyph);
        const summary = createTextElement('span');
        summary.append(
            createTextElement('strong', '', metric.value),
            createTextElement('small', '', metric.label),
        );
        if (metric.detail) summary.append(createTextElement('small', '', metric.detail));
        card.append(icon, summary);
        if (metric.section) {
            const arrow = createTextElement('i', 'fas fa-arrow-right metric-arrow');
            arrow.setAttribute('aria-hidden', 'true');
            card.append(arrow);
        }
        return card;
    });
    document.getElementById('stats-cards').replaceChildren(...metricCards);
    document.getElementById('pending-badge').textContent = stats.pending;
    document.getElementById('applications-badge').textContent = stats.applications;
    document.getElementById('designers-badge').textContent = stats.designers;
    document.getElementById('feedback-badge').textContent = stats.feedback;
    const unreadAccountAlerts =
        accountNotifications.filter((item) => item.status === 'unread').length;
    const totalNotifications = stats.applications + stats.pending + unreadAccountAlerts;
    document.getElementById('notification-count').textContent = totalNotifications;
    document.getElementById('notification-button').setAttribute(
        'aria-label',
        `${stats.applications} pending designer applications and ${stats.pending} pending designs`,
    );

    const totalDesigns = allDesigns.length;
    const totalApprovedDesigns = allDesigns.filter((design) => design.status === 'approved').length;
    const totalRejectedDesigns = allDesigns.filter((design) => design.status === 'rejected').length;
    const totalApplicants = allDesigners.length;
    const totalApprovedApplicants = allDesigners.filter((designer) => designer.application_status === 'approved').length;
    const totalRejectedApplicants = allDesigners.filter((designer) => designer.application_status === 'rejected').length;

    document.getElementById('pending-filter-count').textContent = stats.pending;
    document.getElementById('design-all-filter-count').textContent = totalDesigns;
    document.getElementById('design-approved-filter-count').textContent = totalApprovedDesigns;
    document.getElementById('design-rejected-filter-count').textContent = totalRejectedDesigns;
    document.getElementById('application-filter-count').textContent = stats.applications;
    document.getElementById('application-all-filter-count').textContent = totalApplicants;
    document.getElementById('application-approved-filter-count').textContent = totalApprovedApplicants;
    document.getElementById('application-rejected-filter-count').textContent = totalRejectedApplicants;
    renderNotifications();
}

function getNotificationItems() {
    const pendingApplications = allDesigners
        .filter((designer) => designer.application_status === 'pending')
        .map((designer) => ({
            id: designer.id,
            type: 'application',
            title: designer.full_name || 'Designer applicant',
            subtitle: `${designer.brand_name || 'Brand pending'} • ${designer.email}`,
            created_at: designer.created_at,
            section: 'applications',
        }));

    const pendingDesigns = allDesigns
        .filter((design) => design.status === 'pending')
        .map((design) => ({
            id: design.id,
            type: 'design',
            title: design.title || 'New design',
            subtitle: `${design.designer?.brand_name || 'Designer'} • ${design.category || 'T-Shirts'}`,
            created_at: design.created_at,
            section: 'pending',
        }));

    const accountAlerts = accountNotifications.map((item) => ({
        id: item.user_id,
        type: 'account',
        title: item.email || item.username || 'Locked account',
        subtitle: `Locked ${formatDate(item.created_at)} • IP ${item.ip_address || 'unknown'} • ${item.status}`,
        created_at: item.created_at,
        section: 'account',
        status: item.status,
    }));

    const allItems = [...pendingApplications, ...pendingDesigns, ...accountAlerts]
        .sort((a, b) => new Date(b.created_at || 0) - new Date(a.created_at || 0));

    if (notificationSort === 'application') return allItems.filter((item) => item.type === 'application');
    if (notificationSort === 'design') return allItems.filter((item) => item.type === 'design');
    return allItems;
}

function renderNotifications() {
    const list = document.getElementById('notification-list');
    if (!list) return;

    const items = getNotificationItems();
    if (!items.length) {
        list.innerHTML = '<div class="notification-empty">No pending designer applications or design approvals.</div>';
        return;
    }

    list.innerHTML = items.map((item) => item.type === 'account' ? `
        <div class="notification-item">
            <span class="notification-bullet account">L</span>
            <span class="notification-content">
                <span class="notification-title">${escapeHtml(item.title)}</span>
                <span class="notification-subtitle">${escapeHtml(item.subtitle)}</span>
            </span>
            ${item.status === 'unread'
                ? `<button type="button" class="row-action" data-unlock-user="${escapeHtml(item.id)}">Unlock account</button>`
                : '<span class="notification-time">Resolved</span>'}
        </div>
    ` : `
        <button type="button" class="notification-item" data-notify-section="${item.section}" data-notify-id="${escapeHtml(item.id)}">
            <span class="notification-bullet ${item.type}">${item.type === 'application' ? 'A' : 'D'}</span>
            <span class="notification-content">
                <span class="notification-title">${escapeHtml(item.title)}</span>
                <span class="notification-subtitle">${escapeHtml(item.subtitle)}</span>
            </span>
            <span class="notification-time">${escapeHtml(formatDate(item.created_at))}</span>
        </button>
    `).join('');

    list.querySelectorAll('.notification-item[data-notify-section]').forEach((button) => {
        button.addEventListener('click', () => {
            const section = button.dataset.notifySection;
            const id = button.dataset.notifyId;
            if (section === 'applications') {
                showSection('applications');
                applicationFilter = 'pending';
                document.querySelectorAll('[data-application-filter]').forEach((tab) => {
                    tab.classList.toggle('active', tab.dataset.applicationFilter === applicationFilter);
                });
                renderApplications();
                openApplication(id);
            } else {
                showSection('pending');
                designFilter = 'pending';
                document.querySelectorAll('[data-design-filter]').forEach((tab) => {
                    tab.classList.toggle('active', tab.dataset.designFilter === designFilter);
                });
                renderPendingDesigns();
                openDesignReview(id);
            }
            document.getElementById('notification-panel')?.classList.add('hidden');
        });
    });
    list.querySelectorAll('[data-unlock-user]').forEach((button) => {
        button.addEventListener('click', (event) => {
            event.stopPropagation();
            unlockAccount(button.dataset.unlockUser, button);
        });
    });
}

function renderRecentActivity() {
    const recent = allDesigns.slice(0, 5);
    document.getElementById('recent-activity').innerHTML = recent.length ? `
        <table class="admin-table">
            <thead><tr><th>Design</th><th>Designer</th><th>Submitted</th><th>Status</th></tr></thead>
            <tbody>${recent.map((design) => `<tr data-searchable>
                <td><div class="table-identity"><img src="${safeImageUrl(design.thumbnail_url || design.front_image_url)}" alt="" class="table-thumbnail"><div><strong>${escapeHtml(design.title)}</strong><small>${escapeHtml(design.category || 'T-Shirts')}</small></div></div></td>
                <td>${escapeHtml(design.designer?.brand_name)}</td>
                <td>${escapeHtml(formatDate(design.created_at))}</td>
                <td>${statusPill(design.status)}</td>
            </tr>`).join('')}</tbody>
        </table>` : '<div class="empty-state"><h3>No design submissions yet</h3><p>New designer uploads will appear here.</p></div>';
}

function statusPill(status) {
    const label = status === 'approved' ? 'Accepted' : status === 'rejected' ? 'Denied' : 'Pending';
    return `<span class="status-pill status-${escapeHtml(status)}">${label}</span>`;
}

function showSection(section) {
    currentSection = section;
    if (section === 'pending') {
        designFilter = 'all';
        document.querySelectorAll('[data-design-filter]').forEach((tab) => {
            tab.classList.toggle('active', tab.dataset.designFilter === designFilter);
        });
    }
    if (section === 'applications') {
        applicationFilter = 'all';
        document.querySelectorAll('[data-application-filter]').forEach((tab) => {
            tab.classList.toggle('active', tab.dataset.applicationFilter === applicationFilter);
        });
    }
    document.querySelectorAll('.nav-item').forEach((item) => item.classList.remove('active'));
    document.getElementById(`nav-${section}`)?.classList.add('active');
    document.querySelectorAll('.section').forEach((item) => item.classList.add('hidden'));
    const titles = {
        overview: ['Overview', 'Dashboard analytics and insights'],
        pending: ['Design approvals', 'Review and approve designer uploads'],
        applications: ['Designer applications', 'Accept or deny requests to join ClosetX as a designer'],
        designers: ['Designers', 'Accepted designer accounts'],
        feedback: ['Feedback', 'App feedback and design reviews'],
        favorites: ['Shopper saves', 'See how many shoppers saved each design'],
    };
    if (!titles[section]) return;
    document.getElementById('page-title').textContent = titles[section][0];
    document.getElementById('page-subtitle').textContent = titles[section][1];
    document.getElementById(`${section}-section`)?.classList.remove('hidden');
    if (section === 'pending') renderPendingDesigns();
    if (section === 'applications') renderApplications();
    if (section === 'designers') renderDesigners();
    if (section === 'feedback') renderFeedback();
    if (section === 'favorites') renderSavedDesigns();
    applyCurrentSearch();
}

function renderSavedDesigns() {
    const designs = [...allDesigns].sort((a, b) => b.save_count - a.save_count);
    document.getElementById('saved-designs-list').innerHTML = designs.length ? `
        <table class="admin-table">
            <thead><tr><th>Design</th><th>Designer</th><th>Category</th><th>Shopper saves</th><th>Submitted</th></tr></thead>
            <tbody>${designs.map((design) => `<tr data-searchable>
                <td><div class="table-identity"><img src="${safeImageUrl(design.thumbnail_url || design.front_image_url)}" alt="" class="table-thumbnail"><div><strong>${escapeHtml(design.title)}</strong><small>${escapeHtml(design.status || 'Pending')}</small></div></div></td>
                <td>${escapeHtml(design.designer?.brand_name || 'ClosetX Designer')}</td>
                <td>${escapeHtml(design.category || 'T-Shirts')}</td>
                <td><strong>${design.save_count}</strong></td>
                <td>${escapeHtml(formatDate(design.created_at))}</td>
            </tr>`).join('')}</tbody>
        </table>` : '<div class="empty-state"><h3>No designs to monitor yet</h3><p>Shopper saves will appear here after designs are published.</p></div>';
}

function renderPendingDesigns() {
    const designerFilter = document.getElementById('design-designer-filter');
    const designersWithDesigns = new Map();
    allDesigns.forEach((design) => {
        const brandName = design.designer?.brand_name || design.brands?.name || 'ClosetX Designer';
        const designerName = design.designer?.full_name || design.designer?.email;
        const label = designerName && designerName !== brandName
            ? `${brandName} — ${designerName}`
            : brandName;
        designersWithDesigns.set(design.designer_id, label);
    });
    if (designerFilter) {
        const availableDesigners = [...designersWithDesigns.entries()]
            .sort((a, b) => a[1].localeCompare(b[1]));
        designerFilter.innerHTML = '<option value="all">All designers</option>' + availableDesigners
            .map(([id, name]) => `<option value="${escapeHtml(id)}">${escapeHtml(name)}</option>`)
            .join('');
        if (designDesignerFilter !== 'all' && designersWithDesigns.has(designDesignerFilter)) {
            designerFilter.value = designDesignerFilter;
        } else {
            designDesignerFilter = 'all';
            designerFilter.value = 'all';
        }
    }
    const designs = (designFilter === 'all'
        ? allDesigns
        : allDesigns.filter((design) => design.status === designFilter))
        .filter((design) => designDesignerFilter === 'all' || design.designer_id === designDesignerFilter);
    document.getElementById('asset-results-count').textContent = `${designs.length} ${designs.length === 1 ? 'design' : 'designs'}`;
    document.getElementById('pending-designs').innerHTML = designs.length ? `
        <table class="admin-table">
            <thead><tr><th>Design</th><th>Designer</th><th>Category</th><th>Submitted</th><th>Status</th><th>Actions</th></tr></thead>
            <tbody>${designs.map((design) => `<tr data-searchable>
                <td><div class="table-identity"><img src="${safeImageUrl(design.thumbnail_url || design.front_image_url)}" alt="" class="table-thumbnail"><div><strong>${escapeHtml(design.title)}</strong><small>₱${escapeHtml(Number(design.price || 0).toLocaleString())}</small></div></div></td>
                <td>${escapeHtml(design.designer?.brand_name || 'ClosetX Designer')}</td>
                <td>${escapeHtml(design.category || 'T-Shirts')}</td>
                <td>${escapeHtml(formatDate(design.created_at))}</td>
                <td>${statusPill(design.status)}</td>
                <td><div class="row-actions">
                    <button type="button" data-design-id="${escapeHtml(design.id)}" class="row-action">${design.status === 'pending' ? 'Review' : 'Details'} <i class="fas fa-arrow-right"></i></button>
                    <button type="button" data-remove-design="${escapeHtml(design.id)}" class="row-action row-action-danger">Remove</button>
                </div></td>
            </tr>`).join('')}</tbody>
        </table>` : `<div class="empty-state"><span class="empty-state-icon"><i class="far fa-images"></i></span><h3>No matching designs</h3><p>New uploads appear here when designers submit them.</p></div>`;
    document.getElementById('pending-designs').querySelectorAll('[data-design-id]').forEach((button) => {
        button.addEventListener('click', () => openDesignReview(button.dataset.designId));
    });
    document.getElementById('pending-designs').querySelectorAll('[data-remove-design]').forEach((button) => {
        button.addEventListener('click', () => removeDesign(button.dataset.removeDesign, button));
    });
    applyCurrentSearch();
}

function renderApplications() {
    const applications = allDesigners.filter((designer) => applicationFilter === 'all'
        || designer.application_status === applicationFilter);
    const container = document.getElementById('applications-list');
    container.innerHTML = applications.length ? `
        <table class="admin-table">
            <thead><tr><th>Applicant</th><th>Email</th><th>Brand</th><th>Applied</th><th>Status</th><th>Actions</th></tr></thead>
            <tbody>${applications.map((designer) => {
                const name = designer.full_name || 'Designer applicant';
                return `<tr data-searchable>
                    <td><div class="table-identity"><div class="table-avatar">${escapeHtml(name.slice(0, 2).toUpperCase())}</div><div><strong>${escapeHtml(name)}</strong><small>${escapeHtml(designer.id)}</small></div></div></td>
                    <td>${escapeHtml(designer.email)}</td>
                    <td>${escapeHtml(designer.brand_name || 'Not created yet')}</td>
                    <td>${escapeHtml(formatDate(designer.created_at))}</td>
                    <td>${statusPill(designer.application_status)}</td>
                    <td><div class="row-actions">
                        <button type="button" data-application-id="${escapeHtml(designer.id)}" class="row-action">Details</button>
                        ${designer.application_status === 'pending' ? `<button type="button" data-review-application="${escapeHtml(designer.id)}" class="row-action row-action-primary">Review</button>` : ''}
                    </div></td>
                </tr>`;
            }).join('')}</tbody>
        </table>` : '<div class="empty-state"><span class="empty-state-icon"><i class="far fa-id-card"></i></span><h3>No matching applications</h3><p>Designer sign-ups will appear here for review.</p></div>';
    container.querySelectorAll('[data-application-id], [data-review-application]').forEach((button) => {
        button.addEventListener('click', () => openApplication(button.dataset.applicationId || button.dataset.reviewApplication));
    });
    applyCurrentSearch();
}

function openApplication(id) {
    const designer = allDesigners.find((item) => item.id === id);
    if (!designer) return;
    const modal = document.getElementById('applicationModal');
    const rejected = designer.application_status === 'rejected';
    modal.innerHTML = `<div class="bg-white rounded-2xl max-w-2xl w-full max-h-[90vh] overflow-y-auto shadow-2xl">
        <div class="flex items-center justify-between border-b border-gray-200 p-5">
            <div><h2 class="text-xl font-bold text-gray-900">Designer application</h2><p class="text-sm text-gray-500">${escapeHtml(designer.full_name || 'Applicant')}</p></div>
            <button type="button" data-close-modal class="px-3 py-2 text-gray-500" aria-label="Close">✕</button>
        </div>
        <div class="space-y-4 p-5">
            <p><strong>Email:</strong> ${escapeHtml(designer.email)}</p>
            <p><strong>Account created:</strong> ${escapeHtml(formatDate(designer.created_at))}</p>
            <p><strong>Current status:</strong> ${escapeHtml(designer.application_status)}</p>
            ${designer.brand_name ? `<div class="rounded-xl bg-gray-50 p-4"><h3 class="font-semibold">Brand: ${escapeHtml(designer.brand_name)}</h3><p>${escapeHtml(designer.bio || 'No brand description.')}</p><p>${escapeHtml(designer.location || '')}</p></div>` : '<p class="text-gray-500">The applicant has not created a brand yet.</p>'}
            ${designer.application_rejection_reason ? `<div class="rounded-xl bg-red-50 p-4 text-sm text-red-800"><strong>Previous decision:</strong> ${escapeHtml(designer.application_rejection_reason)}</div>` : ''}
            ${designer.application_status === 'pending' ? `<label class="block text-sm font-medium">Denial reason (required if denying)<textarea id="application-reason" rows="3" class="mt-2 w-full rounded-xl border border-gray-200 bg-gray-50 px-4 py-3"></textarea></label><p id="application-error" class="hidden text-sm text-red-700"></p>` : ''}
        </div>
        <div class="flex gap-3 border-t border-gray-200 p-5">
            ${designer.application_status === 'pending' ? `<button type="button" data-deny-application class="flex-1 rounded-xl bg-red-500 px-4 py-3 font-semibold text-white">Deny</button><button type="button" data-accept-application class="flex-1 rounded-xl bg-slate-900 px-4 py-3 font-semibold text-white">Accept</button>` : '<button type="button" data-close-modal class="w-full rounded-xl bg-gray-100 px-4 py-3">Close</button>'}
        </div>
    </div>`;
    modal.classList.remove('hidden');
    modal.querySelectorAll('[data-close-modal]').forEach((button) => button.addEventListener('click', () => closeModal('applicationModal')));
    modal.querySelector('[data-accept-application]')?.addEventListener('click', () => reviewApplication(id, 'approved'));
    modal.querySelector('[data-deny-application]')?.addEventListener('click', () => reviewApplication(id, 'rejected'));
}

async function reviewApplication(id, status) {
    const reason = document.getElementById('application-reason')?.value.trim() || '';
    const errorElement = document.getElementById('application-error');
    if (status === 'rejected' && !reason) {
        errorElement.textContent = 'Add a reason so the applicant knows why the request was denied.';
        errorElement.classList.remove('hidden');
        return;
    }
    try {
        const { data, error } = await closetxSupabase.functions.invoke(
            'review-designer-application',
            { body: { designerId: id, status, reason } },
        );
        if (error) throw error;
        if (!data?.success) throw new Error(data?.error || 'Could not save the application decision.');
        closeModal('applicationModal');
        await refreshData();
        if (!data.emailSent) {
            showDashboardError(
                data.warning || 'The application decision was saved, but its email notification could not be sent.',
            );
        }
    } catch (error) {
        console.error('Could not review designer application:', error);
        const message = await edgeFunctionErrorMessage(error);
        if (errorElement) {
            errorElement.textContent = message;
            errorElement.classList.remove('hidden');
        } else showDashboardError(`Could not save the application decision: ${message}`);
    }
}

function openDesignReview(id) {
    const design = allDesigns.find((item) => item.id === id);
    if (!design) return;
    const isPending = design.status === 'pending';
    const modal = document.getElementById('approvalModal');
    const previewUrl = escapeHtml(design3dPreviewUrl(design));
    modal.innerHTML = `<div class="bg-white rounded-2xl max-w-5xl w-full max-h-[90vh] overflow-y-auto shadow-2xl">
        <div class="flex items-center justify-between border-b border-gray-200 p-5">
            <div><h2 class="text-xl font-bold text-gray-900">${escapeHtml(design.title)}</h2><p class="text-sm text-gray-500">by ${escapeHtml(design.designer?.brand_name)}</p></div>
            <button type="button" data-close-modal class="px-3 py-2 text-gray-500" aria-label="Close">✕</button>
        </div>
        <div class="p-5">
            <section class="mb-5" aria-labelledby="design-3d-preview-heading">
                <div class="mb-3">
                    <h3 id="design-3d-preview-heading" class="text-base font-bold text-gray-900">Interactive 3D preview</h3>
                    <p class="mt-1 text-sm text-gray-500">Drag to rotate the shirt and scroll or pinch to zoom.</p>
                </div>
                <iframe src="${previewUrl}" title="Interactive 3D preview of ${escapeHtml(design.title)}" class="design-3d-preview" loading="eager"></iframe>
            </section>
            <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
                <figure><img src="${safeImageUrl(design.front_image_url)}" alt="Front artwork" class="h-64 w-full rounded-xl object-contain bg-gray-50"><figcaption class="mt-1 text-center text-xs text-gray-500">Front artwork</figcaption></figure>
                <figure><img src="${safeImageUrl(design.back_image_url)}" alt="Back artwork" class="h-64 w-full rounded-xl object-contain bg-gray-50"><figcaption class="mt-1 text-center text-xs text-gray-500">Back artwork</figcaption></figure>
            </div>
            <div class="mt-4 grid grid-cols-2 gap-3 text-sm"><p><strong>Price:</strong> ₱${escapeHtml(Number(design.price || 0).toLocaleString())}</p><p><strong>Category:</strong> ${escapeHtml(design.category || 'T-Shirts')}</p><p><strong>Colour:</strong> ${escapeHtml(design.shirt_color || '')}</p><p><strong>Submitted:</strong> ${escapeHtml(formatDate(design.created_at))}</p></div>
            <p class="mt-4 whitespace-pre-wrap text-sm">${escapeHtml(design.description || 'No description provided.')}</p>
            ${design.rejection_reason ? `<p class="mt-4 rounded-xl bg-red-50 p-4 text-sm text-red-800"><strong>Denial reason:</strong> ${escapeHtml(design.rejection_reason)}</p>` : ''}
            ${isPending ? `<label class="mt-5 block text-sm font-medium">Denial reason (required if denying)<textarea id="design-reason" rows="3" class="mt-2 w-full rounded-xl border border-gray-200 bg-gray-50 px-4 py-3"></textarea></label><p id="design-error" class="hidden mt-3 text-sm text-red-700"></p>` : ''}
        </div>
        <div class="flex gap-3 border-t border-gray-200 p-5">
            ${isPending ? `<button type="button" data-deny-design class="flex-1 rounded-xl bg-red-500 px-4 py-3 font-semibold text-white">Deny design</button><button type="button" data-accept-design class="flex-1 rounded-xl bg-slate-900 px-4 py-3 font-semibold text-white">Accept and publish</button>` : '<button type="button" data-close-modal class="w-full rounded-xl bg-gray-100 px-4 py-3">Close</button>'}
        </div>
    </div>`;
    modal.classList.remove('hidden');
    modal.querySelectorAll('[data-close-modal]').forEach((button) => button.addEventListener('click', () => closeModal('approvalModal')));
    modal.querySelector('[data-accept-design]')?.addEventListener('click', () => reviewDesign(id, 'approved'));
    modal.querySelector('[data-deny-design]')?.addEventListener('click', () => reviewDesign(id, 'rejected'));
}

async function reviewDesign(id, status) {
    const reason = document.getElementById('design-reason')?.value.trim() || '';
    const errorElement = document.getElementById('design-error');
    if (status === 'rejected' && !reason) {
        errorElement.textContent = 'Add a reason so the designer knows what to change.';
        errorElement.classList.remove('hidden');
        return;
    }
    try {
        const { data, error } = await closetxSupabase.from('designs')
            .update({
                review_status: status,
                rejection_reason: status === 'rejected' ? reason : null,
                reviewed_at: new Date().toISOString(),
                is_published: status === 'approved',
            })
            .eq('id', id)
            .eq('review_status', 'pending')
            .select('id');
        if (error) throw error;
        if (!data?.length) throw new Error('This design has already been reviewed.');
        closeModal('approvalModal');
        await refreshData();
    } catch (error) {
        console.error('Could not review design:', error);
        if (errorElement) {
            errorElement.textContent = error.message;
            errorElement.classList.remove('hidden');
        } else showDashboardError(`Could not save the design decision: ${error.message}`);
    }
}

async function removeDesign(id, button) {
    const design = allDesigns.find((item) => item.id === id);
    if (!design) return;
    const confirmed = await confirmDashboardAction({
        title: 'Remove this design?',
        description: 'This will permanently remove the design and delete its uploaded images from ClosetX.',
        itemName: design.title || 'Untitled design',
        itemDetail: `${design.designer?.brand_name || 'ClosetX Designer'} · ${design.category || 'T-Shirts'}`,
        imageUrl: design.thumbnail_url || design.front_image_url,
        actionLabel: 'Remove design',
    });
    if (!confirmed) return;

    button.disabled = true;
    button.textContent = 'Removing...';
    try {
        const { data, error } = await closetxSupabase.functions.invoke('admin-remove-design', {
            body: { designId: id },
        });
        if (error) throw error;
        await refreshData();
        if (data?.warning) {
            const refreshError = document.getElementById('dashboard-error')?.textContent;
            showDashboardError([
                refreshError,
                `The design was removed, but its uploaded images could not all be cleaned up: ${data.warning}`,
            ].filter(Boolean).join(' '));
        }
    } catch (error) {
        console.error('Could not remove design:', error);
        const message = await edgeFunctionErrorMessage(error);
        showDashboardError(`Could not remove "${design.title}": ${message}`);
        button.disabled = false;
        button.textContent = 'Remove';
    }
}

function renderDesigners() {
    const designers = allDesigners.filter((designer) => designer.application_status === 'approved');
    document.getElementById('designers-grid').innerHTML = designers.length ? `
        <table class="admin-table">
            <thead><tr><th>Designer</th><th>Email</th><th>Brand</th><th>Location</th><th>Joined</th><th>Actions</th></tr></thead>
            <tbody>${designers.map((designer) => `<tr data-searchable>
                <td><strong>${escapeHtml(designer.full_name || 'Designer')}</strong></td><td>${escapeHtml(designer.email)}</td>
                <td>${escapeHtml(designer.brand_name || 'Not created yet')}</td><td>${escapeHtml(designer.location || '—')}</td>
                <td>${escapeHtml(formatDate(designer.created_at))}</td>
                <td><button type="button" data-remove-designer="${escapeHtml(designer.id)}" class="row-action row-action-danger">Remove account</button></td>
            </tr>`).join('')}</tbody>
        </table>` : '<div class="empty-state"><h3>No accepted designers yet</h3><p>Accepted designer accounts will appear here.</p></div>';
    document.getElementById('designers-grid').querySelectorAll('[data-remove-designer]').forEach((button) => {
        button.addEventListener('click', () => removeDesigner(button.dataset.removeDesigner, button));
    });
    applyCurrentSearch();
}

async function removeDesigner(id, button) {
    const designer = allDesigners.find((item) => item.id === id);
    if (!designer) return;

    const name = designer.full_name || designer.email || 'this designer';
    const confirmed = await confirmDashboardAction({
        title: 'Remove this designer?',
        description: 'This will permanently remove the designer, their brand, designs, and uploaded images from ClosetX.',
        itemName: name,
        itemDetail: designer.email,
        actionLabel: 'Remove designer',
    });
    if (!confirmed) return;

    button.disabled = true;
    button.textContent = 'Removing...';
    try {
        const { error } = await closetxSupabase.functions.invoke('admin-remove-designer', {
            body: { designerId: id },
        });
        if (error) throw error;
        allDesigners = allDesigners.filter((item) => item.id !== id);
        allDesigns = allDesigns.filter((item) => item.designer_id !== id);
        await refreshData();
    } catch (error) {
        console.error('Could not remove designer account:', error);
        const message = await edgeFunctionErrorMessage(error);
        showDashboardError(`Could not remove ${name}'s account: ${message}`);
        button.disabled = false;
        button.textContent = 'Remove account';
    }
}

function renderFeedback() {
    const feedback = [...allFeedback].sort((a, b) => {
        if (feedbackSort === 'highest') return (b.rating || 0) - (a.rating || 0);
        if (feedbackSort === 'lowest') return (a.rating || 0) - (b.rating || 0);
        return new Date(b.created_at) - new Date(a.created_at);
    });
    const errorElement = document.getElementById('feedback-error');
    errorElement.classList.toggle('hidden', !feedbackError);
    errorElement.replaceChildren();
    if (feedbackError) errorElement.append(createErrorNotice(feedbackError.message));

    const feedbackList = document.getElementById('feedback-list');
    feedbackList.replaceChildren();
    if (!feedbackError && feedback.length) {
        const list = createTextElement('div', 'space-y-3');
        feedback.forEach((item) => {
            const article = createTextElement(
                'article',
                'rounded-xl border border-gray-200 bg-white p-5',
            );
            article.setAttribute('data-searchable', '');
            const heading = createTextElement(
                'div',
                'flex flex-wrap items-center justify-between gap-2',
            );
            heading.append(
                createTextElement('strong', '', item.author_name || 'ClosetX shopper'),
                createTextElement('span', 'text-sm text-gray-500', formatDate(item.created_at)),
            );
            article.append(heading);
            if (item.author_email) {
                article.append(createTextElement('p', 'mt-1 text-sm text-gray-500', item.author_email));
            }
            appendStarRating(article, item.rating, 'text-amber-600', 'mt-2');
            article.append(createTextElement(
                'p',
                'mt-3 whitespace-pre-wrap text-sm leading-6 text-gray-700',
                item.message,
            ));
            list.append(article);
        });
        feedbackList.append(list);
    } else if (!feedbackError) {
        feedbackList.append(createEmptyState(
            'far fa-comment-dots',
            'No app feedback yet.',
            'Feedback submitted about the ClosetX app will appear here.',
        ));
    }
    renderDesignReviews();
}

function renderDesignReviews() {
    const reviews = [...allDesignReviews].sort((a, b) => {
        if (designReviewSort === 'highest') return (b.rating || 0) - (a.rating || 0);
        if (designReviewSort === 'lowest') return (a.rating || 0) - (b.rating || 0);
        return new Date(b.created_at) - new Date(a.created_at);
    });
    const errorElement = document.getElementById('design-reviews-error');
    errorElement.classList.toggle('hidden', !designReviewsError);
    errorElement.replaceChildren();
    if (designReviewsError) errorElement.append(createErrorNotice(designReviewsError.message));

    const publishedDesigns = allDesigns.filter((design) => design.is_published);
    const designerGroups = new Map();
    publishedDesigns.forEach((design) => {
        const designerId = design.designer_id || design.brand_id || 'unknown';
        const brandName = design.brands?.name || design.designer?.brand_name || 'ClosetX Designer';
        if (!designerGroups.has(designerId)) {
            designerGroups.set(designerId, {
                id: designerId,
                name: brandName,
                designerName: design.designer?.full_name || design.designer?.email || 'Designer',
                logoUrl: design.brands?.logo_url || design.designer?.profile_image_url || '',
                designs: [],
            });
        }
        designerGroups.get(designerId).designs.push(design);
    });
    const designers = [...designerGroups.values()].sort((a, b) => a.name.localeCompare(b.name));
    const reviewByDesign = new Map();
    reviews.forEach((review) => {
        if (!reviewByDesign.has(review.design_id)) reviewByDesign.set(review.design_id, []);
        reviewByDesign.get(review.design_id).push(review);
    });
    const designReviewsList = document.getElementById('design-reviews-list');
    designReviewsList.replaceChildren();
    const activeDesignerIds = new Set(designers.map((designer) => designer.id));
    expandedReviewDesignerIds.forEach((designerId) => {
        if (!activeDesignerIds.has(designerId)) expandedReviewDesignerIds.delete(designerId);
    });
    if (!designReviewsError && designers.length) {
        const brandList = createTextElement('div', 'space-y-4 p-1 sm:p-2');
        designers.forEach((designer, index) => {
            const brandReviews = designer.designs.reduce(
                (total, design) => total + (reviewByDesign.get(design.id)?.length || 0),
                0,
            );
            const expanded = expandedReviewDesignerIds.has(designer.id);
            const brandGroup = createTextElement(
                'section',
                'overflow-hidden rounded-2xl border border-gray-200/80 bg-white shadow-sm transition-all duration-200 hover:-translate-y-0.5 hover:border-violet-200 hover:shadow-lg',
            );
            brandGroup.setAttribute('data-searchable', '');
            brandGroup.dataset.reviewBrandGroup = designer.id;

            const brandId = `design-review-brand-${index}`;
            const brandToggle = createTextElement(
                'button',
                'group flex w-full items-center gap-4 bg-gradient-to-r from-white to-gray-50/70 p-4 text-left transition-colors hover:from-violet-50/60 hover:to-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-violet-500 sm:p-5',
            );
            brandToggle.type = 'button';
            brandToggle.dataset.reviewBrandToggle = '';
            brandToggle.setAttribute('aria-controls', brandId);
            brandToggle.setAttribute('aria-expanded', String(expanded));

            const avatar = createTextElement(
                'span',
                'relative flex h-14 w-14 shrink-0 items-center justify-center overflow-hidden rounded-full bg-gradient-to-br from-violet-100 via-fuchsia-50 to-rose-100 text-lg font-bold text-violet-700 shadow-sm ring-1 ring-white',
            );
            const initials = designer.name
                .split(/\s+/)
                .filter(Boolean)
                .slice(0, 2)
                .map((word) => word[0])
                .join('')
                .toUpperCase();
            avatar.append(createTextElement('span', '', initials || 'C'));
            const logoUrl = safeImageSource(designer.logoUrl);
            if (logoUrl) {
                const logo = createTextElement('img', 'absolute inset-0 h-full w-full object-cover');
                logo.src = logoUrl;
                logo.alt = '';
                logo.addEventListener('error', () => logo.remove());
                avatar.append(logo);
            }

            const brandInfo = createTextElement('span', 'min-w-0 flex-1');
            brandInfo.append(
                createTextElement(
                    'span',
                    'block truncate text-base font-bold text-gray-900 transition-colors group-hover:text-violet-800',
                    designer.name,
                ),
                createTextElement(
                    'span',
                    'mt-0.5 block truncate text-sm text-gray-500',
                    `Designed by ${designer.designerName}`,
                ),
            );
            const brandMeta = createTextElement(
                'span',
                'hidden shrink-0 items-center gap-2 rounded-full bg-violet-50 px-3 py-1.5 text-xs font-semibold text-violet-700 sm:inline-flex',
                `${brandReviews} review${brandReviews === 1 ? '' : 's'}`,
            );
            const reviewIcon = createTextElement('i', 'fas fa-star text-[10px] text-amber-500');
            reviewIcon.setAttribute('aria-hidden', 'true');
            brandMeta.prepend(reviewIcon);
            const brandIcon = createTextElement(
                'i',
                `fas ${expanded ? 'fa-chevron-up' : 'fa-chevron-down'} flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-gray-50 text-xs text-gray-500 transition-all group-hover:bg-violet-100 group-hover:text-violet-700`,
            );
            brandIcon.setAttribute('aria-hidden', 'true');
            brandToggle.append(avatar, brandInfo, brandMeta, brandIcon);

            const brandPanel = createTextElement(
                'div',
                `review-brand-panel${expanded ? ' is-open' : ''}`,
            );
            brandPanel.id = brandId;
            brandPanel.dataset.reviewBrandPanel = '';
            brandPanel.inert = !expanded;
            brandPanel.setAttribute('aria-hidden', String(!expanded));
            const brandPanelContent = createTextElement(
                'div',
                'review-brand-panel-content',
            );
            const brandPanelInner = createTextElement(
                'div',
                'border-t border-gray-100 bg-gradient-to-b from-gray-50/80 to-white p-4',
            );
            const designCards = createTextElement('div', 'grid grid-cols-1 gap-4');
            designer.designs.forEach((design) => {
                const designReviews = reviewByDesign.get(design.id) || [];
                const article = createTextElement(
                    'article',
                    'rounded-xl border border-gray-200 bg-white p-5',
                );
                article.setAttribute('data-searchable', '');

                const heading = createTextElement(
                    'div',
                    'flex flex-wrap items-start justify-between gap-3',
                );
                const designIdentity = createTextElement('div');
                designIdentity.append(
                    createTextElement(
                        'h4',
                        'text-lg font-bold text-gray-900',
                        design.title || 'Untitled design',
                    ),
                    createTextElement('p', 'mt-1 text-sm text-gray-500', `Designed by ${designer.designerName}`),
                );
                heading.append(
                    designIdentity,
                    createTextElement('span', 'status-pill status-approved', 'Published'),
                );

                const reviewsSection = createTextElement(
                    'div',
                    'mt-5 border-t border-gray-100 pt-4',
                );
                reviewsSection.append(createTextElement(
                    'h5',
                    'text-sm font-bold uppercase tracking-wide text-gray-500',
                    `Reviews (${designReviews.length})`,
                ));
                if (designReviews.length) {
                    const reviewList = createTextElement('div', 'mt-2 space-y-2');
                    designReviews.forEach((review) => {
                        const profile = review.profiles || {};
                        const reviewerName = review.author_name || profile.full_name || 'ClosetX shopper';
                        const reviewCard = createTextElement('div', 'rounded-xl bg-gray-50 p-3');
                        const reviewHeading = createTextElement(
                            'div',
                            'flex flex-wrap items-center justify-between gap-2',
                        );
                        reviewHeading.append(
                            createTextElement('strong', 'text-sm text-gray-800', reviewerName),
                            createTextElement(
                                'span',
                                'text-sm text-gray-500',
                                formatDate(review.created_at),
                            ),
                        );
                        const reviewDetails = createTextElement(
                            'div',
                            'mt-1 flex flex-wrap items-center gap-2',
                        );
                        const rating = Number(review.rating);
                        const stars = Number.isFinite(rating)
                            ? Math.max(0, Math.min(5, Math.round(rating)))
                            : 0;
                        const starLabel = createTextElement(
                            'span',
                            'text-amber-600',
                            `${'★'.repeat(stars)}${'☆'.repeat(5 - stars)}`,
                        );
                        starLabel.setAttribute('aria-label', `${stars} out of 5 stars`);
                        reviewDetails.append(starLabel);
                        if (profile.email) {
                            reviewDetails.append(
                                createTextElement('span', 'text-sm text-gray-500', profile.email),
                            );
                        }
                        reviewCard.append(
                            reviewHeading,
                            reviewDetails,
                            createTextElement(
                                'p',
                                'mt-2 whitespace-pre-wrap text-sm leading-5 text-gray-700',
                                review.comment,
                            ),
                        );
                        reviewList.append(reviewCard);
                    });
                    reviewsSection.append(reviewList);
                } else {
                    reviewsSection.append(createTextElement(
                        'p',
                        'mt-3 text-sm text-gray-500',
                        'No reviews for this design yet.',
                    ));
                }
                article.append(heading, reviewsSection);
                designCards.append(article);
            });
            brandPanelInner.append(designCards);
            brandPanelContent.append(brandPanelInner);
            brandPanel.append(brandPanelContent);
            brandToggle.addEventListener('click', () => {
                const willExpand = !brandPanel.classList.contains('is-open');
                if (willExpand) {
                    expandedReviewDesignerIds.clear();
                    designReviewsList.querySelectorAll('[data-review-brand-group]').forEach((group) => {
                        const otherPanel = group.querySelector('[data-review-brand-panel]');
                        const otherToggle = group.querySelector('[data-review-brand-toggle]');
                        if (otherPanel === brandPanel) return;
                        setReviewPanelExpanded(otherPanel, otherToggle, false);
                    });
                    expandedReviewDesignerIds.add(designer.id);
                } else {
                    expandedReviewDesignerIds.delete(designer.id);
                }
                setReviewPanelExpanded(brandPanel, brandToggle, willExpand);
            });
            brandGroup.append(brandToggle, brandPanel);
            brandList.append(brandGroup);
        });
        designReviewsList.append(brandList);
    } else if (!designReviewsError) {
        designReviewsList.append(createEmptyState(
            'far fa-star',
            'No published designer designs yet.',
            'Published designs and their reviews will appear here.',
        ));
    }
    applyCurrentSearch();
}

function closeModal(id) {
    document.getElementById(id)?.classList.add('hidden');
}

function confirmDashboardAction({ title, description, itemName, itemDetail, imageUrl, actionLabel }) {
    const dialog = document.getElementById('confirmationModal');
    const image = document.getElementById('confirmation-image');
    const imageSource = safeImageSource(imageUrl);
    document.getElementById('confirmation-title').textContent = title;
    document.getElementById('confirmation-description').textContent = description;
    document.getElementById('confirmation-item-name').textContent = itemName;

    const detail = document.getElementById('confirmation-item-detail');
    detail.textContent = itemDetail || '';
    detail.classList.toggle('hidden', !itemDetail);

    image.classList.toggle('hidden', !imageSource);
    document.getElementById('confirmation-image-placeholder').classList.toggle('hidden', Boolean(imageSource));
    if (imageSource) image.src = imageSource;
    else image.removeAttribute('src');

    dialog.querySelector('[data-confirm-accept]').textContent = actionLabel;

    return new Promise((resolve) => {
        dialog.returnValue = 'cancel';
        dialog.addEventListener('close', () => resolve(dialog.returnValue === 'confirm'), { once: true });
        dialog.querySelector('[data-confirm-cancel]').onclick = () => dialog.close('cancel');
        dialog.querySelector('[data-confirm-accept]').onclick = () => dialog.close('confirm');
        dialog.showModal();
    });
}

async function refreshData() {
    const button = document.getElementById('refresh-dashboard');
    if (button) {
        button.disabled = true;
        button.setAttribute('aria-busy', 'true');
    }
    try {
        await loadDashboard();
    } finally {
        if (button) {
            button.disabled = false;
            button.removeAttribute('aria-busy');
        }
    }
}
