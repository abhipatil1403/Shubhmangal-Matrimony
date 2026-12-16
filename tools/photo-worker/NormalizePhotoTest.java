import java.awt.Color;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import javax.imageio.IIOImage;
import javax.imageio.ImageIO;
import javax.imageio.ImageWriteParam;
import javax.imageio.stream.MemoryCacheImageOutputStream;

final class NormalizePhotoTest {
    private NormalizePhotoTest() {}

    static byte[] syntheticJpeg() throws IOException {
        BufferedImage image = new BufferedImage(2048, 1024, BufferedImage.TYPE_INT_RGB);
        var canvas = image.createGraphics();
        canvas.setColor(Color.RED);
        canvas.fillRect(0, 0, 1024, 1024);
        canvas.setColor(Color.BLUE);
        canvas.fillRect(1024, 0, 1024, 1024);
        canvas.dispose();
        var writer = ImageIO.getImageWritersByFormatName("JPEG").next();
        var buffer = new ByteArrayOutputStream();
        try (var output = new MemoryCacheImageOutputStream(buffer)) {
            writer.setOutput(output);
            var parameters = writer.getDefaultWriteParam();
            parameters.setProgressiveMode(ImageWriteParam.MODE_DEFAULT);
            writer.write(null, new IIOImage(image, null, null), parameters);
        } finally {
            writer.dispose();
        }
        return buffer.toByteArray();
    }

    private static byte[] withSourceMetadata(byte[] jpeg) throws IOException {
        byte[] exif = {
            'E', 'x', 'i', 'f', 0, 0,
            'I', 'I', 42, 0, 8, 0, 0, 0,
            1, 0, 0x12, 0x01, 3, 0, 1, 0, 0, 0, 6, 0, 0, 0,
            0, 0, 0, 0,
        };
        byte[] comment = "synthetic private metadata".getBytes(StandardCharsets.US_ASCII);
        var buffer = new ByteArrayOutputStream();
        buffer.write(jpeg, 0, 2);
        buffer.write(new byte[]{(byte) 0xff, (byte) 0xe1, 0, (byte) (exif.length + 2)});
        buffer.write(exif);
        buffer.write(new byte[]{(byte) 0xff, (byte) 0xfe, 0, (byte) (comment.length + 2)});
        buffer.write(comment);
        buffer.write(jpeg, 2, jpeg.length - 2);
        return buffer.toByteArray();
    }

    private static void check(boolean condition, String reason) {
        if (!condition) throw new AssertionError(reason);
    }

    private static void assertRejected(byte[] bytes, String reason) throws IOException {
        try {
            NormalizePhoto.normalize(bytes);
        } catch (NormalizePhoto.Rejected expected) {
            return;
        }
        throw new AssertionError(reason);
    }

    public static void main(String[] args) throws IOException {
        byte[] source = syntheticJpeg();
        if (args.length == 1 && args[0].equals("--fixture")) {
            System.out.write(withSourceMetadata(source));
            System.out.flush();
            return;
        }
        var result = NormalizePhoto.normalize(withSourceMetadata(source));
        check(result.width() == 800 && result.height() == 1600, "EXIF orientation or dimension cap failed");
        check(Arrays.equals(result.jpeg(), NormalizePhoto.normalize(withSourceMetadata(source)).jpeg()), "Output is not repeatable");
        check(result.jpeg().length <= NormalizePhoto.MAX_BYTES, "Output exceeded the byte cap");
        String output = new String(result.jpeg(), StandardCharsets.ISO_8859_1);
        check(!output.contains("Exif") && !output.contains("synthetic private metadata"), "User metadata survived normalization");
        BufferedImage decoded = ImageIO.read(new ByteArrayInputStream(result.jpeg()));
        var top = new Color(decoded.getRGB(400, 100));
        var bottom = new Color(decoded.getRGB(400, 1500));
        check(top.getRed() > 200 && bottom.getBlue() > 200, "Pixel rotation or color changed unexpectedly");

        assertRejected(new byte[NormalizePhoto.MAX_BYTES + 1], "Overlarge source accepted");
        assertRejected(new byte[]{(byte) 0xff, (byte) 0xd8, (byte) 0xff, (byte) 0xd9}, "Empty JPEG accepted");
        assertRejected(new byte[]{(byte) 0x89, 0x50, 0x4e, 0x47}, "Non-JPEG accepted");
        assertRejected(Arrays.copyOf(source, source.length - 20), "Truncated JPEG accepted");
        assertRejected(Arrays.copyOf(source, source.length + 1), "Trailing data accepted");
        byte[] badScan = Arrays.copyOf(source, source.length / 2);
        badScan[badScan.length - 2] = (byte) 0xff;
        badScan[badScan.length - 1] = (byte) 0xd9;
        assertRejected(badScan, "Incomplete scan with an apparent EOI accepted");

        byte[] oversizedFrame = source.clone();
        int frame = 2;
        while (!(Byte.toUnsignedInt(oversizedFrame[frame]) == 0xff && Byte.toUnsignedInt(oversizedFrame[frame + 1]) == 0xc2)) {
            frame += 2 + ((Byte.toUnsignedInt(oversizedFrame[frame + 2]) << 8) | Byte.toUnsignedInt(oversizedFrame[frame + 3]));
        }
        oversizedFrame[frame + 7] = 0x20;
        assertRejected(oversizedFrame, "Overlarge frame accepted");
        System.out.println("JPEG resize, orientation, metadata stripping, byte and dimension limits, and malformed data checks passed.");
    }
}
