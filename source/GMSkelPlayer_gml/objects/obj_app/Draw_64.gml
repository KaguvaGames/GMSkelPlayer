if (mode == "autotest") test_draw();
else if (mode == "speed") demo_speed_draw();
else if (mode == "shots") test_demo_shots();
else if (mode == "film" || mode == "quick") kraken_film_draw(mode == "quick");
else {
    demo_screen();
    demo_draw();
}
