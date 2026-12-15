// Rebuild css/tailwind.css after changing classes in the HTML or JS (from admin-dashboard/):
//   npx tailwindcss@3.4.17 -c tailwind.config.cjs -o css/tailwind.css --minify
module.exports = {
    content: ['./*.html', './js/*.js'],
    theme: {
        extend: {
            colors: {
                primary: '#475569',
                secondary: '#F1F5F9',
                accent: '#475569',
                dark: '#0F172A',
            },
        },
    },
};
