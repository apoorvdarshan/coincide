// Copy buttons, the screenshot tabs, and the one moment of motion: the stamps landing on load.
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

if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
  document.documentElement.classList.add('motion');
}
