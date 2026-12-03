const PlateArt = {
  hero: { src: "/assets/plates/hero.jpg", alt: "Roman forum blueprint with Talos beside the temple" },
  one: { src: "/assets/plates/one.jpg", alt: "Single Roman temple doorway with one statue" },
  trade: { src: "/assets/plates/trade.jpg", alt: "Two Roman statues exchanging across a balance scale" },
  order: { src: "/assets/plates/order.jpg", alt: "Roman statues in a measured procession" },
  built: { src: "/assets/plates/built.jpg", alt: "Finished Roman basilica blueprint" },
  hub: { src: "/assets/plates/hub.jpg", alt: "Pantheon dome with statues in niches" },
  cohort: { src: "/assets/plates/cohort.jpg", alt: "Roman cohort in widening formation" },
  conviction: { src: "/assets/plates/conviction.jpg", alt: "Roman votive shrine with sealed chest" },
  wave: { src: "/assets/plates/wave.jpg", alt: "Neptune and aqueduct arches like waves" },
  split: { src: "/assets/plates/split.jpg", alt: "Roman fountain splitting into four streams" },
  band: { src: "/assets/plates/band.jpg", alt: "Amphitheater seats climbing from a milestone" },
  milestone: { src: "/assets/plates/milestone.jpg", alt: "Roman road with milestone markers" },
  stack: { src: "/assets/plates/stack.jpg", alt: "Stacked Doric Ionic Corinthian orders" },
  networks: { src: "/assets/plates/networks.jpg", alt: "Imperial roads radiating from a forum" },
  close: { src: "/assets/plates/close.jpg", alt: "Roman triumphal arch blueprint" },
};

function mountPlates(root = document) {
  root.querySelectorAll("[data-plate]").forEach((el) => {
    const key = el.dataset.plate;
    const art = PlateArt[key];
    if (!art) return;
    const img = document.createElement("img");
    img.src = art.src + (key === "hero" ? "?v=talos" : key === "milestone" ? "?v=color3" : "?v=color");
    img.alt = art.alt;
    img.loading = key === "hero" ? "eager" : "lazy";
    img.decoding = "async";
    el.replaceChildren(img);
  });
}