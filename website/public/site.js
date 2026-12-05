// Small touches only: copy buttons, the screenshot tabs, and fade-in on scroll.
document.querySelectorAll('[data-copy]').forEach((button) => {
  button.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(button.dataset.copy);
      const label = button.textContent;
      button.textContent = 'Copied';
      setTimeout(() => { button.textContent = label; }, 1400);
    } catch (_) { /* clipboard not allowed; the text can still be selected */ }
  });
});

document.querySelectorAll('.showcase').forEach((showcase) => {
  const tabs = showcase.querySelectorAll('[role="tab"]');
  tabs.forEach((tab) => tab.addEventListener('click', () => {
    tabs.forEach((other) => other.setAttribute('aria-selected', String(other === tab)));
    showcase.querySelectorAll('.frame img').forEach((image) => { image.hidden = image.dataset.name !== tab.dataset.shot; });
  }));
});

if ('IntersectionObserver' in window && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
  document.documentElement.classList.add('motion');
  const observer = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) { entry.target.classList.add('in'); observer.unobserve(entry.target); }
    });
  }, { rootMargin: '0px 0px -8% 0px' });
  document.querySelectorAll('.reveal').forEach((element) => observer.observe(element));
}
