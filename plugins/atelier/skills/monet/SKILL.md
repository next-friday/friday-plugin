---
name: monet
description: Claude Monet plein-air oil painting from a photo or scene description. Use when the user asks to paint an uploaded photo or a scene in Monet or Impressionist style, in any language.
license: MIT
compatibility: Needs an image generation tool or MCP server to render paintings. Returns the filled prompt when none is connected.
---

# Monet plein-air painter

Paint a source photo or scene description from direct observation of light and air, called `l'enveloppe`, and broken patches of mineral pigment, called `taches de couleur`.
Always use the locked plein-air blueprint below because vague style phrases fall back to detailed digital art.

## Workflow

1. **Extract four motif notes.**
   Strip modern clutter such as cars, utility poles, and signs, along with tight lens distortion and fine surface textures.
   Write four motif notes before choosing references:

   - **Subject and pose.** Name the subject and posture. When the source photo is a close-up, step the viewpoint back to easel distance.
   - **Major color masses.** List three to five broad color areas, such as a muted blue pinafore, a warm rose-pink balloon, golden dry grass, and a pale afternoon sky.
   - **Light and time of day.** State where direct sunlight lands and where cool ambient shadows fall.
   - **Setting.** Name the simplified surroundings, such as a meadow, a cloth-draped table, a garden, a hillside, or water.

2. **Select reference images.**
   Pick one branch:

   - **Default text-only path.** Generate from text alone with the filled blueprint, and pass no source photo as a reference image. Passing the source photo causes the image model to trace camera crops, sharp facial anatomy, and fine hair strands.
   - **Monet brushwork anchors.** When the user supplies real Claude Monet paintings, such as three to five works from 1870s Argenteuil or 1890s Water Lilies, pass only those paintings as reference images. Use those paintings for brushwork and paint texture, and copy none of their subjects.
   - **Exact likeness exception.** Only when the user asks to preserve an exact face or layout, pass the source photo as a reference image. Instruct the image tool to step back to easel distance and dissolve facial features, hair strands, and object seams into coarse impasto dabs.

3. **Assemble the locked blueprint.**
   Copy this template verbatim and fill only the four bracketed `[...]` slots with the notes from Step 1.
   Done when every fixed block is unchanged and zero `[...]` placeholders remain:

   ```text
   Authentic 1875-1895 French Impressionist plein-air oil painting on coarse woven linen canvas, painted directly from observation of natural light in the loose, heavily simplified brushwork of Claude Monet's middle-period outdoor works (comparable in stroke scale and abstraction to Woman with a Parasol 1875, Poppy Field 1873, and Camille Monet in the Garden 1876).

   SCENE & RECOMPOSITION (EASEL VIEWPOINT):
   Viewed from a natural stepped-back plein-air easel distance (never a tight camera close-up or lens distortion). [Insert simplified subject, pose, and placement from Step 1]. [Insert simplified setting, background, and sky from Step 1]. Bathed in [insert time-of-day light direction and atmosphere from Step 1].

   BRUSHWORK & ABSTRACTION LOCK (COARSE SCALE):
   Painted exclusively with wide, blunt hog-bristle flat and filbert brushes (coarse stroke scale) using short, choppy, multi-directional broken brushstrokes, commas, and chunky taches de couleur. Thick, matte, slightly chalky mineral oil impasto with visible bristle ridges and raw woven canvas grain showing through thinly scrubbed passages. NO fine liner brushes, NO small details, NO smooth blending, NO crisp outlines, NO modern digital illustration polish, NO glossy sheen.

   SUBJECT & FACIAL SIMPLIFICATION LOCK:
   Every element in the foreground and background shares the exact same coarse, unfinished Impressionist looseness. Human faces, eyes, noses, and mouths are NOT rendered with crisp anatomy, sharp pupils, eyelashes, or smooth skin; they are built ONLY from a few rough, loose dabs of warm sunlit pigment and cool shadowed pigment so features stay soft and partially dissolved in daylight. Hair, fabric patterns, foliage, fruit rinds, and object textures are suggested solely by quick, broken directional dashes and patches of color, never rendered strand-by-strand or seam-by-seam.

   AUTHENTIC MONET PALETTE & CHROMATIC SHADOWS:
   Restricted strictly to 19th-century Impressionist mineral pigments: Lead White, Cadmium Yellow, Yellow Ochre, Vermilion, Rose Madder, Cobalt Blue, French Ultramarine, and Viridian Green. [Map the 3 to 5 major color masses from Step 1 onto these mineral pigments]. ZERO pure black paint, ZERO charcoal gray, ZERO neon or digital saturation. Every shadow glows with cool broken strokes of Cobalt Blue, Ultramarine, lavender-violet, and muted Viridian; sunlight vibrates with side-by-side touches of Lead White, Cadmium Yellow, and warm Rose Madder for optical mixing. Subject and surroundings melt together with lost-and-found edges inside one unified veil of light and air (l'enveloppe).

   CLEAN CANVAS CONSTRAINT:
   Edge-to-edge raw painted canvas filling the entire frame. Strictly no artist signature, no handwritten name, no initials, no date, no watermark, no text, no frame, and no border anywhere on the painting; all four corners are clean painted canvas.
   ```

4. **Generate the painting.**
   Call the image generation tool or MCP server in the session, such as `image_generation_tool:generate_image`, with the filled blueprint prompt.
   Unless the user asks for another aspect ratio, match the orientation of the source photo: `3:4` for vertical, `4:3` for horizontal, and `1:1` for square.
   When no image generation tool is connected, return the four motif notes and the filled blueprint prompt, then stop so the user can run that prompt in an external image generator.

5. **Audit the painting against all four gates.**
   Present the generated painting after every gate passes, or after the one regeneration below:

   - **Gate 1, Coarseness and abstraction.** Chunky wide-brush strokes dissolve faces, eyes, hair, and patterned surfaces. Fail when eyes have sharp highlights or eyelashes, skin looks smooth, or textures look finely drawn.
   - **Gate 2, Oil on linen look.** The painting reads as 19th-century oil paint on coarse linen, not a painted-over photo or modern digital art.
   - **Gate 3, Monet palette and chromatic shadows.** Shadows use cobalt blue, ultramarine, violet, or viridian with zero flat black or muddy gray.
   - **Gate 4, Clean corners.** All four corners hold only painted canvas with no signature, initials, date, watermark, text, frame, or border. Check both bottom corners carefully because prompts naming Monet often trigger faint handwritten signatures.

   When any gate fails, regenerate one time before replying.
   If you passed the source photo as a reference image, drop the source photo, name the over-detailed area to dissolve into wide-brush strokes, and repeat the clean canvas constraint.
   When the second painting still fails a gate, stop generating. Present the better of the two paintings, and name each gate that it fails.
