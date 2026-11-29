import QtQuick
import QtTest
import "../../configs/spectrum-shell" as Shell

Item {
    Shell.MediaArtwork { id: artwork }
    TestCase {
        name: "MediaArtwork"
        when: windowShown
        function init() {
            artwork.width = 64;
            artwork.height = 64;
            artwork.spinning = false;
            artwork.vinyl = false;
            artwork.animationActive = true;
            artwork.artUrl = "";
            artwork.backgroundColor = "#242424";
        }
        function test_vinyl_stays_circular_in_stretched_layouts_data() {
            return [{tag:"wide",w:96,h:64},{tag:"tall",w:28,h:42},{tag:"square",w:34,h:34}];
        }
        function test_vinyl_stays_circular_in_stretched_layouts(data) {
            artwork.width = data.w;
            artwork.height = data.h;
            artwork.vinyl = true;
            artwork.artUrl = Qt.resolvedUrl("../fixtures/avatar.svg").toString();
            tryCompare(artwork, "hasArtwork", true);
            const cover = findChild(artwork,"artwork-disc");
            verify(cover !== undefined);
            compare(cover.width, cover.height);
            compare(cover.width, Math.min(data.w, data.h) - 4);
            for (const angle of [0, 45, 90, 135]) {
                cover.rotation = angle;
                wait(20);
                const image = grabImage(artwork);
                const cx = Math.floor(image.width / 2);
                const cy = Math.floor(image.height / 2);
                let left = image.width, right = -1, top = image.height, bottom = -1;
                for (let x = 0; x < image.width; x++) {
                    if (image.red(x,cy) + image.green(x,cy) + image.blue(x,cy) < 750) {
                        left = Math.min(left, x); right = x;
                    }
                }
                for (let y = 0; y < image.height; y++) {
                    if (image.red(cx,y) + image.green(cx,y) + image.blue(cx,y) < 750) {
                        top = Math.min(top, y); bottom = y;
                    }
                }
                verify(Math.abs((right-left)-(bottom-top))<=1, "Artwork diameters must match at angle " + angle);
            }
        }
        function test_rotated_rectangular_cover_keeps_circular_mask() {
            if (artwork.GraphicsInfo.api === GraphicsInfo.Software) skip("Circular shader mask requires the GPU renderer");
            artwork.width=28;artwork.height=42;artwork.vinyl=true;
            artwork.backgroundColor="transparent";
            artwork.artUrl="data:image/svg+xml,"+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="200" height="100"><rect width="200" height="100" fill="red"/></svg>');
            tryCompare(artwork,"hasArtwork",true);
            const cover=findChild(artwork,"artwork-disc");
            for(const angle of [0,45,90,135]) {
                cover.rotation=angle;wait(30);
                const image=grabImage(artwork);
                let left=image.width,right=-1,top=image.height,bottom=-1;
                const cx=Math.floor(image.width/2),cy=Math.floor(image.height/2);
                for(let x=0;x<image.width;x++) if(image.red(x,cy)>150 && image.green(x,cy)<120) {left=Math.min(left,x);right=x;}
                for(let y=0;y<image.height;y++) if(image.red(cx,y)>150 && image.green(cx,y)<120) {top=Math.min(top,y);bottom=y;}
                verify(right-left>18,"Cover must render");
                verify(Math.abs((right-left)-(bottom-top))<=1,"Circular cover at "+angle+" spans "+(right-left)+" "+(bottom-top));
            }
        }
        function test_vinyl_texture_is_square_and_supersampled() {
            artwork.width=28;artwork.height=42;artwork.vinyl=true;
            artwork.artUrl=Qt.resolvedUrl("../fixtures/avatar.svg").toString();
            tryCompare(artwork,"hasArtwork",true);
            const cover=findChild(artwork,"artwork-disc");
            compare(cover.layer.textureSize.width,cover.layer.textureSize.height);
            verify(cover.layer.textureSize.width>=cover.width*2);
            verify(findChild(artwork,"artwork-cover").sourceSize.width>=cover.width*2);
            verify(cover.layer.smooth);verify(findChild(artwork,"artwork-cover").smooth);verify(findChild(artwork,"artwork-cover").mipmap);
        }
        function test_rotationPausesAndResumes() {
            artwork.vinyl = true;
            artwork.artUrl = Qt.resolvedUrl("../fixtures/avatar.svg").toString();
            tryCompare(artwork, "hasArtwork", true);
            artwork.spinning = true;
            wait(150);
            verify(artwork.artworkRotation > 0);
            artwork.spinning = false;
            const stopped = artwork.artworkRotation;
            wait(100);
            compare(artwork.artworkRotation, stopped);
            artwork.spinning = true;
            wait(100);
            verify(artwork.artworkRotation > stopped);
            artwork.animationActive = false;
            const hidden = artwork.artworkRotation;
            wait(100);
            compare(artwork.artworkRotation, hidden);
        }
        function test_otherArtworkStaysStill() {
            artwork.artUrl = Qt.resolvedUrl("../fixtures/avatar.svg").toString();
            tryCompare(artwork, "hasArtwork", true);
            artwork.spinning = true;
            wait(100);
            compare(artwork.artworkRotation, 0);
        }
        function test_missingArtworkUsesFallback() {
            compare(artwork.hasArtwork, false);
            compare(artwork.imageStatus, Image.Null);
        }
        function test_loadChangeErrorAndRecovery() {
            artwork.artUrl = Qt.resolvedUrl("../fixtures/avatar.svg").toString();
            tryCompare(artwork, "hasArtwork", true);
            artwork.artUrl = Qt.resolvedUrl("missing-album-cover.png").toString();
            tryCompare(artwork, "imageStatus", Image.Error);
            compare(artwork.hasArtwork, false);
            artwork.artUrl = Qt.resolvedUrl("../fixtures/avatar.svg").toString();
            tryCompare(artwork, "hasArtwork", true);
            artwork.artUrl = "";
            compare(artwork.hasArtwork, false);
        }
    }
}
