// AND-01. Run as a Java 17 source file against the exporter's pinned bundletool.
import com.android.bundle.Config.Compression.AssetModuleCompression;
import com.android.tools.build.bundletool.io.AppBundleSerializer;
import com.android.tools.build.bundletool.model.AppBundle;
import java.nio.file.Path;
import java.util.zip.ZipFile;

class CompressAssets {
    public static void main(String[] args) throws Exception {
        try (ZipFile source = new ZipFile(args[0])) {
            AppBundle bundle = AppBundle.buildFromZip(source);
            var config = bundle.getBundleConfig().toBuilder();
            config.getCompressionBuilder().setInstallTimeAssetModuleDefaultCompression(
                    AssetModuleCompression.COMPRESSED);
            var result = bundle.toBuilder().setBundleConfig(config.build()).build();
            new AppBundleSerializer().writeToDisk(result, Path.of(args[1]));
        }
    }
}
