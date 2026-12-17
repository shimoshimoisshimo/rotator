(() => {
  const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  const sections = document.querySelectorAll(".section, .site-footer");
  sections.forEach((el) => el.classList.add("reveal"));

  if (reduce || !("IntersectionObserver" in window)) {
    sections.forEach((el) => el.classList.add("is-visible"));
    return;
  }

  const io = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          entry.target.classList.add("is-visible");
          io.unobserve(entry.target);
        }
      });
    },
    { rootMargin: "0px 0px -8% 0px", threshold: 0.12 }
  );

  sections.forEach((el) => io.observe(el));

  // Cycle HUD mock states so the hero reads as live priority, not a static poster.
  const range = document.querySelector(".hud-range");
  const labels = ["", "DEADZONE", "TOO FAR", "MELEE"];
  const colors = ["", "#e33a30", "#b0b0b0", "#5996ff"];
  let i = 0;

  if (range) {
    window.setInterval(() => {
      i = (i + 1) % labels.length;
      range.textContent = labels[i];
      range.style.color = colors[i] || "";
      range.style.opacity = labels[i] ? "1" : "0";
      range.style.animation = "none";
    }, 3200);
  }
})();
