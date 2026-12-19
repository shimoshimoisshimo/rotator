(() => {
  const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  const sections = document.querySelectorAll(".section, .site-footer");
  sections.forEach((el) => el.classList.add("reveal"));

  if (!reduce && "IntersectionObserver" in window) {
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
  } else {
    sections.forEach((el) => el.classList.add("is-visible"));
  }

  // Cycle HUD mock states so the hero reads as live priority, not a static poster.
  const range = document.querySelector(".hud-range");
  const labels = ["", "DEADZONE", "TOO FAR", "MELEE"];
  const colors = ["", "#e33a30", "#b0b0b0", "#5996ff"];
  let i = 0;

  if (range && !reduce) {
    window.setInterval(() => {
      i = (i + 1) % labels.length;
      range.textContent = labels[i];
      range.style.color = colors[i] || "";
      range.style.opacity = labels[i] ? "1" : "0";
      range.style.animation = "none";
    }, 3200);
  }

  // Class tabs for Cooldown Manager spell lists.
  document.querySelectorAll("[data-cdm-tabs]").forEach((root) => {
    const tabs = Array.from(root.querySelectorAll('[role="tab"]'));
    const panels = Array.from(root.querySelectorAll('[role="tabpanel"]'));
    if (!tabs.length || !panels.length) return;

    const activate = (tab) => {
      tabs.forEach((t) => {
        const on = t === tab;
        t.setAttribute("aria-selected", on ? "true" : "false");
        t.tabIndex = on ? 0 : -1;
      });
      panels.forEach((panel) => {
        const on = panel.id === tab.getAttribute("aria-controls");
        panel.hidden = !on;
      });
    };

    tabs.forEach((tab) => {
      tab.addEventListener("click", () => activate(tab));
      tab.addEventListener("keydown", (event) => {
        const idx = tabs.indexOf(tab);
        let next = -1;
        if (event.key === "ArrowRight" || event.key === "ArrowDown") {
          next = (idx + 1) % tabs.length;
        } else if (event.key === "ArrowLeft" || event.key === "ArrowUp") {
          next = (idx - 1 + tabs.length) % tabs.length;
        } else if (event.key === "Home") {
          next = 0;
        } else if (event.key === "End") {
          next = tabs.length - 1;
        }
        if (next < 0) return;
        event.preventDefault();
        tabs[next].focus();
        activate(tabs[next]);
      });
    });
  });
})();
