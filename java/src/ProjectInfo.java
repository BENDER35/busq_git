import java.nio.file.*;
/** Versión Java multiplataforma de busq_git. */
public class ProjectInfo {
  public static void main(String[] a) throws Exception {
    System.out.println("busq_git — versión Java (Linux / Windows)");
    Path r = Paths.get("..","README.md");
    if (Files.exists(r)) { System.out.println("--- README ---");
      int i=0; for (String l: Files.readAllLines(r)) { System.out.println(l); if(++i>=15) break; } }
    System.out.println("Uso: java -jar build/ProjectInfo.jar");
  }
}
