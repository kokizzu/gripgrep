BEGIN {
    for (i = 1; i <= rows; i++) {
        row = start_row + i
        value = "haystack"
        if (needle_every > 0 && row % needle_every == 0) value = "needle"
        else if (target_every > 0 && row % target_every == 0) value = "target-42"
        else if (near_prefix_every > 0 && row % near_prefix_every == 0) value = near_prefix_text
        printf "row-%06d %s\n", row, value
    }
}
