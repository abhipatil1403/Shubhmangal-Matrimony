import java.awt.Graphics2D;
import java.awt.RenderingHints;
import java.awt.geom.AffineTransform;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import javax.imageio.IIOImage;
import javax.imageio.ImageIO;
import javax.imageio.ImageReadParam;
import javax.imageio.ImageReader;
import javax.imageio.ImageWriteParam;
import javax.imageio.ImageWriter;
import javax.imageio.stream.MemoryCacheImageInputStream;
import javax.imageio.stream.MemoryCacheImageOutputStream;

/** Decode only a bounded 8-bit grayscale or RGB JPEG and write a fresh sRGB JPEG. */
final class NormalizePhoto {
    static final int MAX_BYTES = 2 * 1024 * 1024;
    static final int MAX_SOURCE_EDGE = 4096;
    static final int MAX_OUTPUT_EDGE = 1600;

    static final class Rejected extends IOException {
        private static final long serialVersionUID = 1L;
    }
    record Result(int width, int height, byte[] jpeg) {}
    private record Source(byte[] jpeg, int width, int height, int orientation) {}

    private NormalizePhoto() {}

    static Result normalize(byte[] input) throws IOException {
        Source source = inspect(input);
        BufferedImage decoded = decode(source);
        BufferedImage output = orientAndResize(source, decoded);
        byte[] jpeg = encode(output);
        if (jpeg.length > MAX_BYTES) throw new Rejected();
        return new Result(output.getWidth(), output.getHeight(), jpeg);
    }

    private static Source inspect(byte[] input) throws Rejected {
        if (input.length < 4 || input.length > MAX_BYTES || octet(input, 0) != 0xff || octet(input, 1) != 0xd8) {
            throw new Rejected();
        }
        ByteArrayOutputStream sanitized = new ByteArrayOutputStream(input.length);
        sanitized.write(input, 0, 2);
        int width = 0;
        int height = 0;
        int orientation = 0;
        boolean sawScan = false;
        int offset = 2;
        while (offset < input.length) {
            int start = offset;
            if (octet(input, offset++) != 0xff) throw new Rejected();
            while (offset < input.length && octet(input, offset) == 0xff) offset++;
            if (offset >= input.length) throw new Rejected();
            int marker = octet(input, offset++);
            if (marker == 0xd9) {
                if (!sawScan || offset != input.length) throw new Rejected();
                sanitized.write(input, start, offset - start);
                return new Source(sanitized.toByteArray(), width, height, orientation == 0 ? 1 : orientation);
            }
            if (marker < 0xc0 || (marker >= 0xd0 && marker <= 0xd8) || offset + 2 > input.length) {
                throw new Rejected();
            }
            int length = word(input, offset);
            if (length < 2 || length > input.length - offset) throw new Rejected();
            int end = offset + length;
            if (frame(marker)) {
                if (marker > 0xc2 || width != 0 || length < 8 || octet(input, offset + 2) != 8) {
                    throw new Rejected();
                }
                height = word(input, offset + 3);
                width = word(input, offset + 5);
                int components = octet(input, offset + 7);
                if (width < 1 || height < 1 || width > MAX_SOURCE_EDGE || height > MAX_SOURCE_EDGE ||
                    (components != 1 && components != 3) || length != 8 + components * 3) {
                    throw new Rejected();
                }
            }
            if (marker == 0xe1 && orientation == 0) orientation = readOrientation(input, offset + 2, end);
            // Remove all user metadata before calling the native codec, including ICC profiles and comments.
            if ((marker < 0xe0 || marker > 0xef) && marker != 0xfe) {
                sanitized.write(input, start, end - start);
            }
            offset = end;
            if (marker == 0xda) {
                if (width == 0) throw new Rejected();
                sawScan = true;
                offset = scanEnd(input, end);
                sanitized.write(input, end, offset - end);
            }
        }
        throw new Rejected();
    }

    private static int scanEnd(byte[] input, int offset) throws Rejected {
        while (offset < input.length) {
            if (octet(input, offset++) != 0xff) continue;
            int start = offset - 1;
            while (offset < input.length && octet(input, offset) == 0xff) offset++;
            if (offset >= input.length) break;
            int marker = octet(input, offset++);
            if (marker != 0 && (marker < 0xd0 || marker > 0xd7)) return start;
        }
        throw new Rejected();
    }

    private static boolean frame(int marker) {
        return marker >= 0xc0 && marker <= 0xcf && marker != 0xc4 && marker != 0xc8 && marker != 0xcc;
    }

    private static int octet(byte[] input, int index) {
        return Byte.toUnsignedInt(input[index]);
    }

    private static int word(byte[] input, int index) {
        return (octet(input, index) << 8) | octet(input, index + 1);
    }

    private static int readOrientation(byte[] input, int start, int end) {
        if (end - start < 14 || input[start] != 'E' || input[start + 1] != 'x' ||
            input[start + 2] != 'i' || input[start + 3] != 'f' || word(input, start + 4) != 0) return 0;
        ByteBuffer tiff = ByteBuffer.wrap(input, start + 6, end - start - 6).slice();
        int order = Short.toUnsignedInt(tiff.getShort(0));
        if (order == 0x4949) tiff.order(ByteOrder.LITTLE_ENDIAN);
        else if (order != 0x4d4d) return 0;
        if (tiff.getShort(2) != 42) return 0;
        int ifd = tiff.getInt(4);
        if (ifd < 8 || ifd > tiff.limit() - 2) return 0;
        int count = Short.toUnsignedInt(tiff.getShort(ifd));
        if (count > (tiff.limit() - ifd - 2) / 12) return 0;
        for (int offset = ifd + 2; count > 0; count--, offset += 12) {
            if (tiff.getShort(offset) == 0x112 && tiff.getShort(offset + 2) == 3 && tiff.getInt(offset + 4) == 1) {
                int value = tiff.getShort(offset + 8);
                return value >= 1 && value <= 8 ? value : 0;
            }
        }
        return 0;
    }

    private static BufferedImage decode(Source source) throws IOException {
        ImageReader reader = ImageIO.getImageReadersByFormatName("JPEG").next();
        boolean[] warning = {false};
        reader.addIIOReadWarningListener((ignored, message) -> warning[0] = true);
        try (var bytes = new MemoryCacheImageInputStream(new ByteArrayInputStream(source.jpeg()))) {
            reader.setInput(bytes, true, true);
            if (reader.getWidth(0) != source.width() || reader.getHeight(0) != source.height()) throw new Rejected();
            ImageReadParam options = reader.getDefaultReadParam();
            int sample = Math.max(1, Math.max(source.width(), source.height()) / MAX_OUTPUT_EDGE);
            options.setSourceSubsampling(sample, sample, 0, 0);
            BufferedImage decoded = reader.read(0, options);
            if (warning[0] || decoded == null) throw new Rejected();
            return decoded;
        } catch (IOException | IllegalArgumentException malformed) {
            throw new Rejected();
        } finally {
            reader.dispose();
        }
    }

    private static BufferedImage orientAndResize(Source source, BufferedImage input) {
        double scale = Math.min(1, (double) MAX_OUTPUT_EDGE / Math.max(source.width(), source.height()));
        int width = Math.max(1, (int) Math.round(source.width() * scale));
        int height = Math.max(1, (int) Math.round(source.height() * scale));
        boolean swap = source.orientation() >= 5;
        BufferedImage output = new BufferedImage(swap ? height : width, swap ? width : height, BufferedImage.TYPE_INT_RGB);
        AffineTransform orientation = switch (source.orientation()) {
            case 2 -> new AffineTransform(-1, 0, 0, 1, width, 0);
            case 3 -> new AffineTransform(-1, 0, 0, -1, width, height);
            case 4 -> new AffineTransform(1, 0, 0, -1, 0, height);
            case 5 -> new AffineTransform(0, 1, 1, 0, 0, 0);
            case 6 -> new AffineTransform(0, 1, -1, 0, height, 0);
            case 7 -> new AffineTransform(0, -1, -1, 0, height, width);
            case 8 -> new AffineTransform(0, -1, 1, 0, 0, width);
            default -> new AffineTransform();
        };
        orientation.scale((double) width / input.getWidth(), (double) height / input.getHeight());
        Graphics2D canvas = output.createGraphics();
        try {
            canvas.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BICUBIC);
            canvas.drawImage(input, orientation, null);
        } finally {
            canvas.dispose();
        }
        return output;
    }

    private static byte[] encode(BufferedImage image) throws IOException {
        ImageWriter writer = ImageIO.getImageWritersByFormatName("JPEG").next();
        ByteArrayOutputStream buffer = new ByteArrayOutputStream();
        try (var bytes = new MemoryCacheImageOutputStream(buffer)) {
            writer.setOutput(bytes);
            ImageWriteParam options = writer.getDefaultWriteParam();
            options.setCompressionMode(ImageWriteParam.MODE_EXPLICIT);
            options.setCompressionQuality(0.86f);
            writer.write(null, new IIOImage(image, null, null), options);
        } finally {
            writer.dispose();
        }
        return buffer.toByteArray();
    }

    public static void main(String[] args) throws IOException {
        try {
            Result result = normalize(System.in.readNBytes(MAX_BYTES + 1));
            DataOutputStream output = new DataOutputStream(System.out);
            output.writeInt(result.width());
            output.writeInt(result.height());
            output.write(result.jpeg());
            output.flush();
        } catch (Rejected rejected) {
            System.exit(2);
        }
    }
}
